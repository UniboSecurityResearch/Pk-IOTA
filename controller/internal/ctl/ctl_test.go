package ctl

import (
	"context"
	"encoding/base64"
	"encoding/hex"
	"fmt"
	"io"
	"log/slog"
	"math/big"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	p4v1 "github.com/p4lang/p4runtime/go/p4/v1"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/certs"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/config"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/ledger"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/testutil"
)

// Table ids of internal/testdata/pkiota.p4info.txtpb.
const (
	idThumb  = 33554433
	idDmac   = 33554434
	idSender = 33554435
	idPolicy = 33554436
)

func TestTrust(t *testing.T) {
	now := time.Now()
	derA := testutil.Cert(t, "A", now.Add(-time.Hour), now.Add(time.Hour), 0)
	derB := testutil.Cert(t, "B", now.Add(time.Hour), now.Add(2*time.Hour), 0) // not yet valid
	a, _ := certs.Parse(derA)
	b, _ := certs.Parse(derB)
	tr := NewTrust(certs.Policy{})
	issue := func(c *certs.Cert, notAfter time.Time) (bool, string) {
		return tr.Apply(ledger.Event{Kind: ledger.Issue, ID: c.ID, DER: c.DER, NotAfter: notAfter})
	}
	if ch, r := issue(a, now.Add(30*time.Minute)); !ch || r != "" {
		t.Fatalf("issue A: %v %q", ch, r)
	}
	if ch, _ := issue(a, time.Time{}); ch {
		t.Fatal("duplicate issuance changed the set")
	}
	issue(b, time.Time{})
	if act := tr.Active(now); len(act) != 1 || act[0].ID != a.ID {
		t.Fatalf("active %v", act)
	}
	// the ledger notAfter (30 min) is earlier than the certificate's (1 h)
	if act := tr.Active(now.Add(45 * time.Minute)); len(act) != 0 {
		t.Fatal("ledger notAfter not applied")
	}
	if act := tr.Active(now.Add(70 * time.Minute)); len(act) != 1 || act[0].ID != b.ID {
		t.Fatal("B should be valid after its notBefore and A expired")
	}
	if next := tr.NextChange(now); !next.Equal(now.Add(30 * time.Minute)) {
		t.Fatalf("next change %v", next)
	}
	// wrong key, garbage DER
	if ch, r := tr.Apply(ledger.Event{Kind: ledger.Issue, ID: [32]byte{1}, DER: derA}); ch || !strings.Contains(r, "SHA-256") {
		t.Fatalf("wrong key accepted: %v %q", ch, r)
	}
	if ch, r := tr.Apply(ledger.Event{Kind: ledger.Issue, ID: [32]byte{2}, DER: []byte("junk")}); ch || !strings.Contains(r, "invalid") {
		t.Fatalf("junk accepted: %v %q", ch, r)
	}
	// revocation is final
	if ch, _ := tr.Apply(ledger.Event{Kind: ledger.Revoke, ID: a.ID}); !ch {
		t.Fatal("revocation did not change the set")
	}
	if ch, r := issue(a, time.Time{}); ch || !strings.Contains(r, "final") {
		t.Fatalf("re-issuance after revocation: %v %q", ch, r)
	}
	if act := tr.Active(now); len(act) != 0 {
		t.Fatal("revoked certificate still active")
	}
	bad := [32]byte{1}
	rejectedID := hex.EncodeToString(bad[:])
	statuses := map[string]CertStatus{}
	for _, r := range tr.Records(now) {
		statuses[r.ID] = r.Status
	}
	if statuses[a.IDHex()] != Revoked || statuses[b.IDHex()] != Pending ||
		statuses[rejectedID] != Rejected {
		t.Fatalf("statuses %v", statuses)
	}
}

// lab is a controller with a file ledger and fake switches.
type lab struct {
	t        *testing.T
	dir      string
	ledger   string
	cfg      *config.Config
	ctl      *Controller
	switches []*testutil.FakeSwitch
	cancel   context.CancelFunc
	done     chan struct{}
}

func newLab(t *testing.T, nSwitches int, extra string) *lab {
	t.Helper()
	return newLabWith(t, nSwitches, extra, "../testdata/pkiota.p4info.txtpb")
}

func newLabWith(t *testing.T, nSwitches int, extra, p4infoPath string) *lab {
	t.Helper()
	return newLabOpts(t, nSwitches, extra, p4infoPath, "500ms", nil)
}

// newLabOpts: wrap (if not nil) replaces the ledger source before the start.
func newLabOpts(t *testing.T, nSwitches int, extra, p4infoPath, resync string,
	wrap func(ledger.Source) ledger.Source) *lab {
	t.Helper()
	l := &lab{t: t, dir: t.TempDir()}
	l.ledger = filepath.Join(l.dir, "ledger.jsonl")
	p4info, err := filepath.Abs(p4infoPath)
	if err != nil {
		t.Fatal(err)
	}
	json := filepath.Join(l.dir, "prog.json")
	os.WriteFile(json, []byte(`{"program": "test"}`), 0o644)
	commands := filepath.Join(l.dir, "commands.txt")
	os.WriteFile(commands, []byte("table_add dmac_forward forward_to_port 00:00:00:00:00:01 => 1\n"+
		"table_add dmac_forward forward_to_port 00:00:00:00:00:02 => 2\n"+
		"table_add thumbprint_table NoAction 0x1234 =>\n"), 0o644)
	// extra may set its own policy
	policy := "policy: {allow_none: true}"
	if strings.Contains(extra, "policy:") {
		policy = ""
	}
	var sws strings.Builder
	for i := 0; i < nSwitches; i++ {
		f := testutil.StartFakeSwitch(t, "127.0.0.1:0")
		t.Cleanup(f.Stop)
		l.switches = append(l.switches, f)
		fmt.Fprintf(&sws, "  - {name: s%d, address: %q, json: %q, p4info: %q, commands: %q}\n",
			i+1, f.Addr, json, p4info, commands)
	}
	cfg, err := config.Parse([]byte(fmt.Sprintf(`
name: test
gui: {listen: "off"}
ledger: {backend: file, poll: 30ms, file: {path: %q}}
resync: %s
events_log: %q
%s
%s
switches:
%s`, l.ledger, resync, filepath.Join(l.dir, "events.jsonl"), policy, extra, sws.String())))
	if err != nil {
		t.Fatal(err)
	}
	l.cfg = cfg
	l.ctl, err = New(cfg, slog.New(slog.NewTextHandler(io.Discard, nil)))
	if err != nil {
		t.Fatal(err)
	}
	if wrap != nil {
		l.ctl.src = wrap(l.ctl.src)
	}
	ctx, cancel := context.WithCancel(context.Background())
	l.cancel, l.done = cancel, make(chan struct{})
	go func() { defer close(l.done); l.ctl.Run(ctx) }()
	t.Cleanup(func() { cancel(); <-l.done })
	return l
}

// slowSource: a ledger whose every poll takes delay (a slow RPC).
type slowSource struct {
	ledger.Source
	delay time.Duration
}

func (s slowSource) Poll(ctx context.Context) ([]ledger.Event, error) {
	select {
	case <-time.After(s.delay):
	case <-ctx.Done():
	}
	return s.Source.Poll(ctx)
}

// TestExpiryDuringSlowPoll: an expiry that falls while the ledger is being
// polled removes the entry right after the poll, not at the next resync.
func TestExpiryDuringSlowPoll(t *testing.T) {
	l := newLabOpts(t, 1, "", "../testdata/pkiota.p4info.txtpb", "1h", func(s ledger.Source) ledger.Source {
		return slowSource{s, 400 * time.Millisecond}
	})
	now := time.Now()
	c, _ := certs.Parse(testutil.Cert(t, "short", now.Add(-time.Minute), now.Add(time.Hour), 0))
	notAfter := now.Add(3 * time.Second).Truncate(time.Second) // the ledger has whole seconds
	l.issue(c.DER, notAfter)
	l.waitThumbs(0, c)
	testutil.Eventually(t, time.Until(notAfter)+1500*time.Millisecond, "expired entry removed", func() bool {
		return len(l.thumbs(0)) == 0
	})
}

func (l *lab) issue(der []byte, notAfter time.Time) {
	l.append(fmt.Sprintf(`{"op":"issue","der":"%s","not_after":%d}`, base64.StdEncoding.EncodeToString(der), notAfter.Unix()))
}

func (l *lab) revoke(c *certs.Cert) {
	l.append(fmt.Sprintf(`{"op":"revoke","id":"%s"}`, c.IDHex()))
}

func (l *lab) append(line string) {
	f, err := os.OpenFile(l.ledger, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o644)
	if err != nil {
		l.t.Fatal(err)
	}
	f.WriteString(line + "\n")
	f.Close()
}

// thumbs returns the thumbprints in the thumbprint_table of switch i.
func (l *lab) thumbs(i int) map[string]bool {
	out := map[string]bool{}
	for _, te := range l.switches[i].Entries(idThumb) {
		out[fmt.Sprintf("%040x", new(big.Int).SetBytes(te.GetMatch()[0].GetExact().GetValue()))] = true
	}
	return out
}

func (l *lab) waitThumbs(i int, want ...*certs.Cert) {
	l.t.Helper()
	testutil.Eventually(l.t, 10*time.Second, fmt.Sprintf("s%d thumbprints %d", i+1, len(want)), func() bool {
		got := l.thumbs(i)
		if len(got) != len(want) {
			return false
		}
		for _, c := range want {
			if !got[c.ThumbprintHex()] {
				return false
			}
		}
		return len(l.switches[i].Entries(idSender)) == len(want)
	})
}

func TestControllerEndToEnd(t *testing.T) {
	now := time.Now()
	l := newLab(t, 2, "")
	a, _ := certs.Parse(testutil.Cert(t, "server", now.Add(-time.Minute), now.Add(time.Hour), 2048))
	b, _ := certs.Parse(testutil.Cert(t, "client", now.Add(-time.Minute), now.Add(time.Hour), 0))

	// configuration: pipeline, static entries (not the thumbprint line of
	// commands.txt), policy
	for i := range l.switches {
		testutil.Eventually(t, 10*time.Second, "configured", func() bool {
			return l.switches[i].HasPipeline() && len(l.switches[i].Entries(idDmac)) == 2 &&
				l.switches[i].Default(idPolicy) != nil
		})
		if len(l.thumbs(i)) != 0 {
			t.Fatalf("s%d: thumbprints from commands.txt installed", i+1)
		}
		pol := l.switches[i].Default(idPolicy).GetAction().GetAction().GetParams()
		if len(pol) != 2 || pol[0].GetValue()[0] != 1 || pol[1].GetValue()[0] != 0 {
			t.Fatalf("policy params %v", pol)
		}
	}

	l.issue(a.DER, now.Add(time.Hour))
	l.issue(b.DER, now.Add(time.Hour))
	l.waitThumbs(0, a, b)
	l.waitThumbs(1, a, b)

	l.revoke(a)
	l.waitThumbs(0, b)
	l.waitThumbs(1, b)

	// expiry: the ledger notAfter removes the entry without any event
	c, _ := certs.Parse(testutil.Cert(t, "short", now.Add(-time.Minute), now.Add(time.Hour), 0))
	l.issue(c.DER, time.Now().Add(1500*time.Millisecond))
	l.waitThumbs(0, b, c)
	l.waitThumbs(0, b)

	// an entry written behind the controller's back is removed at resync
	sw, _ := l.ctl.Switch("s1")
	e, _ := sw.info.Build(TableThumbprint, "NoAction", []string{"0xdead"}, nil, 0)
	if err := sw.write(context.Background(), update(p4v1.Update_INSERT, e.TableEntry())); err != nil {
		t.Fatal(err)
	}
	l.waitThumbs(0, b)

	// switch restart: a new switch on the same address gets everything back
	addr := l.switches[1].Addr
	l.switches[1].Stop()
	testutil.Eventually(t, 10*time.Second, "s2 down", func() bool {
		s, _ := l.ctl.Switch("s2")
		return !s.state().Ready
	})
	l.switches[1] = testutil.StartFakeSwitch(t, addr)
	t.Cleanup(l.switches[1].Stop)
	l.waitThumbs(1, b)

	// measurements in the events log and in the records
	var rec *CertRecord
	for _, r := range l.ctl.trust.Records(time.Now()) {
		if r.ID == a.IDHex() {
			rec = &r
		}
	}
	if rec == nil || rec.Status != Revoked || rec.Installed["s1"].IsZero() || rec.Removed["s1"].IsZero() ||
		rec.Removed["s1"].Before(rec.Installed["s1"]) {
		t.Fatalf("record of A: %+v", rec)
	}
	log, _ := os.ReadFile(filepath.Join(l.dir, "events.jsonl"))
	for _, want := range []string{`"type":"ledger"`, `"op":"insert"`, `"op":"delete"`, `"state":"ready"`, a.ThumbprintHex()} {
		if !strings.Contains(string(log), want) {
			t.Fatalf("events log without %s", want)
		}
	}
}

func TestManagedTablesAreReadOnly(t *testing.T) {
	l := newLab(t, 1, "")
	testutil.Eventually(t, 10*time.Second, "configured", func() bool { s, _ := l.ctl.Switch("s1"); return s.state().Ready })
	sw, _ := l.ctl.Switch("s1")
	ctx := context.Background()
	if err := sw.AddEntry(ctx, TableThumbprint, "NoAction", []string{"0x1"}, nil, 0); err == nil {
		t.Fatal("manual thumbprint accepted")
	}
	if err := sw.AddEntry(ctx, "dmac_forward", "forward_to_port", []string{"00:00:00:00:00:09"}, []string{"3"}, 0); err != nil {
		t.Fatal(err)
	}
	tables, err := sw.Tables(ctx)
	if err != nil {
		t.Fatal(err)
	}
	var ref string
	for _, tv := range tables {
		if tv.Name == "dmac_forward" {
			if len(tv.Entries) != 3 {
				t.Fatalf("dmac_forward has %d entries", len(tv.Entries))
			}
			for _, e := range tv.Entries {
				if e.Match[0] == "0x9" {
					ref = e.Ref
				}
			}
		}
		if tv.Name == TableThumbprint && !tv.Managed {
			t.Fatal("thumbprint_table not marked managed")
		}
	}
	if ref == "" {
		t.Fatal("added entry not listed")
	}
	if err := sw.DeleteEntry(ctx, "dmac_forward", ref); err != nil {
		t.Fatal(err)
	}
	if n := len(l.switches[0].Entries(idDmac)); n != 2 {
		t.Fatalf("%d dmac entries after delete", n)
	}
	if err := sw.DeleteEntry(ctx, "dmac_forward", "garbage!"); err == nil {
		t.Fatal("bad reference accepted")
	}
}

// A restarted controller must not reload an unchanged program: that would
// reset the tables and the flow registers of extraction_v2.
func TestControllerRestartKeepsPipeline(t *testing.T) {
	now := time.Now()
	l := newLab(t, 1, "")
	a, _ := certs.Parse(testutil.Cert(t, "server", now.Add(-time.Minute), now.Add(time.Hour), 0))
	l.issue(a.DER, now.Add(time.Hour))
	l.waitThumbs(0, a)
	l.cancel()
	<-l.done

	c2, err := New(l.cfg, slog.New(slog.NewTextHandler(io.Discard, nil)))
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() { defer close(done); c2.Run(ctx) }()
	defer func() { cancel(); <-done }()
	testutil.Eventually(t, 10*time.Second, "second controller ready and synced", func() bool {
		sw, _ := c2.Switch("s1")
		st := sw.state()
		return st.Ready && !st.LastSync.IsZero()
	})
	if n := l.switches[0].PipelineLoads(); n != 1 {
		t.Fatalf("program loaded %d times, want 1", n)
	}
	l.waitThumbs(0, a)
}

// sender_check_v2: trusted_serial and cert_block follow the ledger, with
// one certificate per serial and the blocks written before the serial entry
// that selects them.
func TestSenderBlocks(t *testing.T) {
	now := time.Now()
	l := newLabWith(t, 1, "", "../testdata/sender_check_v2.p4info.txtpb")
	var sw *Switch
	testutil.Eventually(t, 10*time.Second, "configured", func() bool {
		sw, _ = l.ctl.Switch("s1")
		return sw.state().Ready
	})
	tid := func(name string) uint32 {
		tb, err := sw.info.Table(name)
		if err != nil {
			t.Fatal(err)
		}
		return tb.GetPreamble().GetId()
	}
	idSerial, idBlock, idTh := tid(TableSerial), tid(TableBlock), tid(TableThumbprint)
	if !sw.state().SenderCheck {
		t.Fatal("sender check not detected")
	}

	mk := func(cn string, serial int64, bits int) *certs.Cert {
		c, err := certs.Parse(testutil.CertSerial(t, cn, big.NewInt(serial), now.Add(-time.Minute), now.Add(time.Hour), bits))
		if err != nil {
			t.Fatal(err)
		}
		return c
	}
	// dup: same serial as a, another key size (a DER of another length);
	// 3072 bits, since the default certificate policy refuses RSA-1024
	a, b, dup := mk("a", 7, 2048), mk("b", 9, 0), mk("dup", 7, 3072)
	l.issue(a.DER, now.Add(time.Hour))
	l.issue(b.DER, now.Add(time.Hour))
	l.issue(dup.DER, now.Add(time.Hour))

	type sel struct{ id, len uint64 }
	serials := func() map[string]sel {
		out := map[string]sel{}
		for _, te := range l.switches[0].Entries(idSerial) {
			m, p := te.GetMatch(), te.GetAction().GetAction().GetParams()
			k := fmt.Sprintf("%d/%x", new(big.Int).SetBytes(m[0].GetExact().GetValue()).Int64(),
				new(big.Int).SetBytes(m[1].GetExact().GetValue()))
			out[k] = sel{new(big.Int).SetBytes(p[0].GetValue()).Uint64(), new(big.Int).SetBytes(p[1].GetValue()).Uint64()}
		}
		return out
	}
	blocks := func() map[string][]byte {
		out := map[string][]byte{}
		for _, te := range l.switches[0].Entries(idBlock) {
			m := te.GetMatch()
			k := fmt.Sprintf("%d/%d", new(big.Int).SetBytes(m[0].GetExact().GetValue()).Int64(),
				new(big.Int).SetBytes(m[1].GetExact().GetValue()).Int64())
			out[k] = te.GetAction().GetAction().GetParams()[0].GetValue()
		}
		return out
	}
	// certificate ids: position of the issuance in the ledger
	const seqA, seqB, seqDup = 1, 2, 3
	wantBlocks := func(seqs []uint64, cs ...*certs.Cert) map[string][]byte {
		out := map[string][]byte{}
		for j, c := range cs {
			_, _, bs, err := certs.Blocks(c.DER)
			if err != nil {
				t.Fatal(err)
			}
			for i, x := range bs {
				out[fmt.Sprintf("%d/%d", seqs[j], i)] = x
			}
		}
		return out
	}
	sameBlocks := func(got, want map[string][]byte) bool {
		if len(got) != len(want) {
			return false
		}
		for k, v := range want {
			// P4Runtime canonical values drop leading zero octets
			if new(big.Int).SetBytes(got[k]).Cmp(new(big.Int).SetBytes(v)) != 0 {
				return false
			}
		}
		return true
	}

	testutil.Eventually(t, 10*time.Second, "a, b installed; dup skipped", func() bool {
		s := serials()
		return len(l.switches[0].Entries(idTh)) == 3 && len(s) == 2 &&
			s["1/7"] == sel{seqA, uint64(len(a.DER))} && s["1/9"] == sel{seqB, uint64(len(b.DER))} &&
			sameBlocks(blocks(), wantBlocks([]uint64{seqA, seqB}, a, b))
	})
	// the skipped certificates are recorded at the end of the reconcile,
	// after the writes seen above
	testutil.Eventually(t, 10*time.Second, "dup reported as skipped", func() bool {
		return strings.Contains(sw.state().SenderSkipped[dup.IDHex()], "serial number already used")
	})

	// revoking a: dup takes serial 7 (MODIFY), with its blocks written first
	// and those of a deleted last
	before := len(l.switches[0].Ops())
	l.revoke(a)
	testutil.Eventually(t, 10*time.Second, "dup installed after the revocation of a", func() bool {
		s := serials()
		return len(s) == 2 && s["1/7"] == sel{seqDup, uint64(len(dup.DER))} && s["1/9"] == sel{seqB, uint64(len(b.DER))} &&
			sameBlocks(blocks(), wantBlocks([]uint64{seqB, seqDup}, b, dup))
	})
	ops := l.switches[0].Ops()[before:]
	modify, firstIns, lastDel := -1, -1, -1
	for i, op := range ops {
		switch {
		case op.TableID == idSerial && op.Type == p4v1.Update_MODIFY:
			modify = i
		case op.TableID == idBlock && op.Type == p4v1.Update_INSERT && firstIns < 0:
			firstIns = i
		case op.TableID == idBlock && op.Type == p4v1.Update_DELETE:
			lastDel = i
		}
	}
	if modify < 0 || firstIns < 0 || lastDel < 0 || !(firstIns < modify && modify < lastDel) {
		t.Fatalf("order of the updates: insert blocks %d, modify serial %d, delete blocks %d (%v)",
			firstIns, modify, lastDel, ops)
	}
	testutil.Eventually(t, 10*time.Second, "dup no longer reported as skipped", func() bool {
		_, still := sw.state().SenderSkipped[dup.IDHex()]
		return !still
	})
}

func TestTrustCertificatePolicy(t *testing.T) {
	now := time.Now()
	weak, _ := certs.Parse(testutil.Cert(t, "weak", now.Add(-time.Hour), now.Add(time.Hour), 1024))
	good, _ := certs.Parse(testutil.Cert(t, "good", now.Add(-time.Hour), now.Add(time.Hour), 2048))
	tr := NewTrust(certs.Policy{MinRSABits: 2048, MaxRSABits: 4096, MinECBits: 256, ForbidSHA1: true})
	if ch, r := tr.Apply(ledger.Event{Kind: ledger.Issue, ID: weak.ID, DER: weak.DER}); ch || !strings.Contains(r, "certificate policy") {
		t.Fatalf("weak certificate: changed=%v reason=%q", ch, r)
	}
	if ch, r := tr.Apply(ledger.Event{Kind: ledger.Issue, ID: good.ID, DER: good.DER}); !ch || r != "" {
		t.Fatalf("good certificate: changed=%v reason=%q", ch, r)
	}
	if act := tr.Active(now); len(act) != 1 || act[0].ID != good.ID {
		t.Fatalf("active %v", act)
	}
	var rec CertRecord
	for _, r := range tr.Records(now) {
		if r.Subject == weak.Subject {
			rec = r
		}
	}
	if rec.Status != Rejected || rec.Thumbprint != weak.ThumbprintHex() || !strings.Contains(rec.Error, "minimum 2048") {
		t.Fatalf("weak record: %+v", rec)
	}
	// a revocation of the rejected certificate does not change the set
	if ch, _ := tr.Apply(ledger.Event{Kind: ledger.Revoke, ID: weak.ID}); ch {
		t.Fatal("revoking a rejected certificate changed the set")
	}
}

func TestFlowLimitsAndLegacyEndpoints(t *testing.T) {
	l := newLabWith(t, 1, `policy:
  allow_none: false
  src_quota: 8
  legacy_endpoints:
    - {address: 10.0.0.9, allow_none: true}`, "../testdata/extraction_v2.p4info.txtpb")
	var sw *Switch
	testutil.Eventually(t, 10*time.Second, "configured", func() bool {
		sw, _ = l.ctl.Switch("s1")
		return sw.state().Ready
	})
	tid := func(name string) uint32 {
		tb, err := sw.info.Table(name)
		if err != nil {
			t.Fatal(err)
		}
		return tb.GetPreamble().GetId()
	}
	lim := l.switches[0].Default(tid(TableFlowLimits))
	if lim == nil || lim.GetAction().GetAction().GetParams()[0].GetValue()[0] != 8 {
		t.Fatalf("pkiota_flow_limits default %v", lim)
	}
	want := "00000000000000000000ffff0a000009"
	for _, table := range []string{TableLegacySrc, TableLegacyDst} {
		es := l.switches[0].Entries(tid(table))
		if len(es) != 1 {
			t.Fatalf("%s: %d entries", table, len(es))
		}
		key := fmt.Sprintf("%032x", new(big.Int).SetBytes(es[0].GetMatch()[0].GetExact().GetValue()))
		ps := es[0].GetAction().GetAction().GetParams()
		if key != want || len(ps) != 2 || ps[0].GetValue()[0] != 1 || ps[1].GetValue()[0] != 0 {
			t.Fatalf("%s entry key %s params %v", table, key, ps)
		}
	}
	if _, err := config.Parse([]byte(`
ledger: {backend: file, file: {path: x}}
policy: {legacy_endpoints: [{address: "not-an-ip"}]}
switches: [{name: s1, address: "127.0.0.1:1", pipeline: attach}]`)); err == nil {
		t.Fatal("bad legacy address accepted")
	}
}

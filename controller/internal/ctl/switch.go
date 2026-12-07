package ctl

import (
	"context"
	"crypto/sha256"
	"crypto/tls"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"fmt"
	"log/slog"
	"math/big"
	"net"
	"os"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/antoninbas/p4runtime-go-client/pkg/client"
	p4cfg "github.com/p4lang/p4runtime/go/p4/config/v1"
	p4v1 "github.com/p4lang/p4runtime/go/p4/v1"
	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/connectivity"
	"google.golang.org/grpc/credentials"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/encoding/prototext"
	"google.golang.org/protobuf/proto"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/certs"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/config"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/p4rt"
)

// Names in the Pk-IOTA P4 programs (testbeds/p4src, testbeds/*/s1).
const (
	TableThumbprint = "thumbprint_table"
	TableSender     = "sender_cert_table"
	TableSerial     = "trusted_serial" // sender_check_v2
	TableBlock      = "cert_block"     // sender_check_v2
	TablePolicy     = "pkiota_policy"
	TableFlowPolicy = "pkiota_flow_policy"
	TableFlowLimits = "pkiota_flow_limits"
	TableLegacySrc  = "legacy_src"
	TableLegacyDst  = "legacy_dst"
	CounterEvents   = "pkiota_events"
)

var electionID = &p4v1.Uint128{High: 0, Low: 1}

// writeBatch: updates per P4Runtime write request.
const writeBatch = 64

// Switch is one simple_switch_grpc and what the controller keeps on it.
type Switch struct {
	cfg  config.Switch
	ctl  *Controller
	log  *slog.Logger
	tls  *tls.Config // nil: plaintext
	kick chan struct{}

	mu           sync.Mutex
	rt           *client.Client // nil until configured
	info         *p4rt.Info
	program      string
	ready        bool
	configuredAt time.Time
	lastSync     time.Time
	lastErr      string
	thumbs       int               // thumbprint_table entries after the last sync
	senders      int               // sender_cert_table / trusted_serial entries after the last sync
	skipped      map[string]string // certificate id -> why it is not in trusted_serial
}

// SwitchState is the GUI view of a switch.
type SwitchState struct {
	Name         string    `json:"name"`
	Address      string    `json:"address"`
	DeviceID     uint64    `json:"device_id"`
	Pipeline     string    `json:"pipeline"`
	Program      string    `json:"program"`
	TLS          bool      `json:"tls"`
	Ready        bool      `json:"ready"`
	ConfiguredAt time.Time `json:"configured_at"`
	LastSync     time.Time `json:"last_sync"`
	LastError    string    `json:"last_error,omitempty"`
	Thumbprints  int       `json:"thumbprints"`
	SenderCerts  int       `json:"sender_certs"`
	SenderCheck  bool      `json:"sender_check"`
	// certificates the sender check cannot hold (id -> reason)
	SenderSkipped map[string]string `json:"sender_skipped,omitempty"`
	Counters      map[string]int64  `json:"counters,omitempty"`
}

func (sw *Switch) Name() string { return sw.cfg.Name }

func (sw *Switch) state() SwitchState {
	sw.mu.Lock()
	defer sw.mu.Unlock()
	s := SwitchState{
		Name: sw.cfg.Name, Address: sw.cfg.Address, DeviceID: sw.cfg.DeviceID,
		Pipeline: sw.cfg.Pipeline, Program: sw.program, TLS: sw.tls != nil, Ready: sw.ready,
		ConfiguredAt: sw.configuredAt, LastSync: sw.lastSync, LastError: sw.lastErr,
		Thumbprints: sw.thumbs, SenderCerts: sw.senders,
	}
	if sw.info != nil {
		_, err := sw.info.Table(TableSender)
		_, err2 := sw.info.Table(TableSerial)
		s.SenderCheck = err == nil || err2 == nil
	}
	if len(sw.skipped) > 0 {
		s.SenderSkipped = map[string]string{}
		for k, v := range sw.skipped {
			s.SenderSkipped[k] = v
		}
	}
	return s
}

func (sw *Switch) current() (*client.Client, *p4rt.Info) {
	sw.mu.Lock()
	defer sw.mu.Unlock()
	return sw.rt, sw.info
}

func (sw *Switch) setReady(ready bool, err error) {
	sw.mu.Lock()
	was := sw.ready
	sw.ready = ready
	if err != nil {
		sw.lastErr = err.Error()
	} else if ready {
		sw.lastErr = ""
	}
	sw.mu.Unlock()
	if was != ready {
		state := map[bool]string{true: "ready", false: "down"}[ready]
		sw.ctl.record(map[string]any{"type": "switch", "switch": sw.cfg.Name, "state": state, "error": errString(err)})
		if ready {
			sw.log.Info("switch configured")
		} else {
			sw.log.Warn("switch not ready", "err", err)
		}
	}
}

func (sw *Switch) trigger() {
	select {
	case sw.kick <- struct{}{}:
	default:
	}
}

// run keeps a P4Runtime session with the switch, reconnecting forever.
func (sw *Switch) run(ctx context.Context) {
	for {
		err := sw.session(ctx)
		sw.mu.Lock()
		sw.rt = nil
		sw.mu.Unlock()
		sw.setReady(false, err)
		if ctx.Err() != nil {
			return
		}
		select {
		case <-ctx.Done():
			return
		case <-time.After(2 * time.Second):
		}
	}
}

func (sw *Switch) session(ctx context.Context) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	creds := insecure.NewCredentials()
	if sw.tls != nil {
		creds = credentials.NewTLS(sw.tls)
	}
	conn, err := grpc.NewClient(sw.cfg.Address, grpc.WithTransportCredentials(creds))
	if err != nil {
		return err
	}
	defer conn.Close()
	p4c := p4v1.NewP4RuntimeClient(conn)
	for waiting := false; ; waiting = true {
		cctx, ccancel := context.WithTimeout(ctx, 5*time.Second)
		_, err = p4c.Capabilities(cctx, &p4v1.CapabilitiesRequest{})
		ccancel()
		if err == nil {
			break
		}
		if !waiting {
			sw.log.Info("waiting for the switch", "address", sw.cfg.Address, "err", err)
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(time.Second):
		}
	}
	rt := client.NewClient(p4c, sw.cfg.DeviceID, electionID)
	arbitration := make(chan bool)
	messages := make(chan *p4v1.StreamMessageResponse, 1000)
	// Run also reconnects after the switch restarts and arbitrates again:
	// every arbitration won (re)configures the switch.
	go rt.Run(ctx, conn, arbitration, messages)
	broken := make(chan struct{})
	go watch(ctx, conn, broken)

	noAnswer := time.After(10 * time.Second)
	for {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-broken:
			sw.setReady(false, errors.New("connection lost"))
		case <-noAnswer:
			sw.log.Error("no arbitration answer: is another controller primary for this switch?")
		case primary := <-arbitration:
			noAnswer = nil
			if !primary {
				sw.setReady(false, errors.New("another controller is primary"))
				continue
			}
			if err := sw.configure(ctx, rt); err != nil {
				sw.setReady(false, err)
				return err
			}
			sw.setReady(true, nil)
			sw.trigger()
		case m := <-messages:
			if e, ok := m.Update.(*p4v1.StreamMessageResponse_Error); ok {
				sw.log.Warn("stream error", "err", prototext.Format(e.Error))
			}
		}
	}
}

// watch reports a broken connection and keeps it connecting.
func watch(ctx context.Context, conn *grpc.ClientConn, broken chan<- struct{}) {
	for {
		s := conn.GetState()
		if s == connectivity.TransientFailure || s == connectivity.Shutdown {
			select {
			case broken <- struct{}{}:
			default:
			}
		}
		if s == connectivity.Idle {
			conn.Connect()
		}
		if !conn.WaitForStateChange(ctx, s) {
			return
		}
	}
}

// configure installs the program (push) or reads it (attach), then the
// static entries and the policy. The trusted thumbprints follow with the
// first reconciliation.
func (sw *Switch) configure(ctx context.Context, rt *client.Client) error {
	ctx, cancel := context.WithTimeout(ctx, time.Minute)
	defer cancel()
	var info *p4rt.Info
	switch sw.cfg.Pipeline {
	case config.Push:
		jsonBytes, err := os.ReadFile(sw.cfg.JSON)
		if err != nil {
			return err
		}
		text, err := os.ReadFile(sw.cfg.P4Info)
		if err != nil {
			return err
		}
		if info, err = p4rt.ParseInfo(text); err != nil {
			return err
		}
		h := sha256.New()
		h.Write(jsonBytes)
		h.Write(text)
		cookie := binary.BigEndian.Uint64(h.Sum(nil))
		// The same program is already running (the controller restarted):
		// reloading it would reset the tables and the flow registers of
		// the extraction_v2 program, breaking established channels.
		cur, err := rt.GetForwardingPipelineConfig(ctx, &p4v1.GetForwardingPipelineConfigRequest{
			DeviceId:     sw.cfg.DeviceID,
			ResponseType: p4v1.GetForwardingPipelineConfigRequest_COOKIE_ONLY,
		})
		if err == nil && cur.GetConfig().GetCookie().GetCookie() == cookie {
			sw.log.Info("program already installed, not reloaded")
			break
		}
		_, err = rt.SetForwardingPipelineConfig(ctx, &p4v1.SetForwardingPipelineConfigRequest{
			DeviceId:   sw.cfg.DeviceID,
			ElectionId: electionID,
			Action:     p4v1.SetForwardingPipelineConfigRequest_VERIFY_AND_COMMIT,
			Config: &p4v1.ForwardingPipelineConfig{
				P4Info:         info.P,
				P4DeviceConfig: jsonBytes,
				Cookie:         &p4v1.ForwardingPipelineConfig_Cookie{Cookie: cookie},
			},
		})
		if err != nil {
			return fmt.Errorf("set pipeline: %w", writeError(err))
		}
	case config.Attach:
		resp, err := rt.GetForwardingPipelineConfig(ctx, &p4v1.GetForwardingPipelineConfigRequest{
			DeviceId:     sw.cfg.DeviceID,
			ResponseType: p4v1.GetForwardingPipelineConfigRequest_P4INFO_AND_COOKIE,
		})
		if err != nil {
			return fmt.Errorf("get pipeline: %w", err)
		}
		if resp.GetConfig().GetP4Info() == nil {
			return errors.New("the switch has no program (start it with a JSON or use pipeline: push)")
		}
		info = &p4rt.Info{P: resp.GetConfig().GetP4Info()}
	}
	sw.mu.Lock()
	sw.rt, sw.info, sw.configuredAt = rt, info, time.Now()
	sw.program = programName(info.P, sw.cfg)
	sw.mu.Unlock()

	if sw.cfg.Commands != "" {
		text, err := os.ReadFile(sw.cfg.Commands)
		if err != nil {
			return err
		}
		entries, err := info.ParseCommands(text)
		if err != nil {
			return fmt.Errorf("%s: %w", sw.cfg.Commands, err)
		}
		for _, e := range entries {
			if e.Table.GetPreamble().GetName() == fullName(info, TableThumbprint) {
				// thumbprints come from the ledger only
				continue
			}
			kind := p4v1.Update_INSERT
			if e.Default {
				kind = p4v1.Update_MODIFY
			}
			err := sw.write(ctx, update(kind, e.TableEntry()))
			if status.Code(err) == codes.AlreadyExists {
				err = sw.write(ctx, update(p4v1.Update_MODIFY, e.TableEntry()))
			}
			if err != nil {
				return fmt.Errorf("%s: %s %s: %w", sw.cfg.Commands, e.TableName(), e.ActionName(), err)
			}
		}
	}
	p := sw.ctl.cfg.Policy
	defaults := []struct {
		table, action string
		params        []string
	}{
		{TablePolicy, "set_policy", []string{bit(p.AllowNone), bit(p.AllowSign)}},
		{TableFlowPolicy, "set_flow_policy", []string{bit(p.AllowUntracked)}},
	}
	if p.SrcQuota > 0 {
		defaults = append(defaults, struct {
			table, action string
			params        []string
		}{TableFlowLimits, "set_flow_limits", []string{strconv.Itoa(p.SrcQuota)}})
	}
	for _, d := range defaults {
		if _, err := info.Table(d.table); err != nil {
			continue
		}
		e, err := info.BuildDefault(d.table, d.action, d.params)
		if err != nil {
			return fmt.Errorf("%s: %w", d.table, err)
		}
		if err := sw.write(ctx, update(p4v1.Update_MODIFY, e.TableEntry())); err != nil {
			return fmt.Errorf("%s: %w", d.table, err)
		}
	}
	// legacy endpoints, in both directions
	for _, l := range p.Legacy {
		key := "0x00000000000000000000ffff" + hex.EncodeToString(net.ParseIP(l.Address).To4())
		for _, table := range []string{TableLegacySrc, TableLegacyDst} {
			if _, err := info.Table(table); err != nil {
				continue
			}
			e, err := info.Build(table, "set_legacy", []string{key}, []string{bit(l.AllowNone), bit(l.AllowSign)}, 0)
			if err != nil {
				return fmt.Errorf("%s %s: %w", table, l.Address, err)
			}
			err = sw.write(ctx, update(p4v1.Update_INSERT, e.TableEntry()))
			if status.Code(err) == codes.AlreadyExists {
				err = sw.write(ctx, update(p4v1.Update_MODIFY, e.TableEntry()))
			}
			if err != nil {
				return fmt.Errorf("%s %s: %w", table, l.Address, err)
			}
		}
	}
	return nil
}

func programName(info *p4cfg.P4Info, cfg config.Switch) string {
	if n := info.GetPkgInfo().GetName(); n != "" {
		return n
	}
	if cfg.JSON != "" {
		base := cfg.JSON[strings.LastIndex(cfg.JSON, "/")+1:]
		return strings.TrimSuffix(base, ".json")
	}
	return "(attached)"
}

func fullName(info *p4rt.Info, table string) string {
	t, err := info.Table(table)
	if err != nil {
		return ""
	}
	return t.GetPreamble().GetName()
}

func bit(b bool) string {
	if b {
		return "1"
	}
	return "0"
}

func update(kind p4v1.Update_Type, te *p4v1.TableEntry) *p4v1.Update {
	return &p4v1.Update{Type: kind, Entity: &p4v1.Entity{Entity: &p4v1.Entity_TableEntry{TableEntry: te}}}
}

// write sends updates in one request.
func (sw *Switch) write(ctx context.Context, updates ...*p4v1.Update) error {
	rt, _ := sw.current()
	if rt == nil {
		return errors.New("not connected")
	}
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	_, err := rt.Write(ctx, &p4v1.WriteRequest{DeviceId: sw.cfg.DeviceID, ElectionId: electionID, Updates: updates})
	return writeError(err)
}

// writeEach writes updates in batches; a batch that fails is retried one
// update at a time, ignoring inserts of present entries and deletes of
// absent ones. It returns the updates that were applied.
func (sw *Switch) writeEach(ctx context.Context, updates []*p4v1.Update) ([]*p4v1.Update, error) {
	var done []*p4v1.Update
	var firstErr error
	for start := 0; start < len(updates); start += writeBatch {
		batch := updates[start:min(start+writeBatch, len(updates))]
		if err := sw.write(ctx, batch...); err == nil {
			done = append(done, batch...)
			continue
		}
		for _, u := range batch {
			err := sw.write(ctx, u)
			c := status.Code(err)
			switch {
			case err == nil:
				done = append(done, u)
			case u.Type == p4v1.Update_INSERT && c == codes.AlreadyExists,
				u.Type == p4v1.Update_DELETE && c == codes.NotFound:
			default:
				if firstErr == nil {
					firstErr = err
				}
			}
		}
	}
	return done, firstErr
}

// writeError adds the per-update errors P4Runtime puts in the status details.
func writeError(err error) error {
	st, ok := status.FromError(err)
	if err == nil || !ok {
		return err
	}
	var msgs []string
	for _, d := range st.Details() {
		if e, ok := d.(*p4v1.Error); ok && codes.Code(e.CanonicalCode) != codes.OK {
			msgs = append(msgs, fmt.Sprintf("%s: %s", codes.Code(e.CanonicalCode), e.Message))
		}
	}
	if len(msgs) == 0 {
		return err
	}
	code := st.Code()
	if len(msgs) == 1 {
		// a single failed update: its own code (AlreadyExists, NotFound ...)
		for _, d := range st.Details() {
			if e, ok := d.(*p4v1.Error); ok && codes.Code(e.CanonicalCode) != codes.OK {
				code = codes.Code(e.CanonicalCode)
			}
		}
	}
	return &updateError{code: code, msg: strings.Join(msgs, "; ")}
}

type updateError struct {
	code codes.Code
	msg  string
}

func (e *updateError) Error() string { return e.msg }

func (e *updateError) GRPCStatus() *status.Status { return status.New(e.code, e.msg) }

// readTable returns every entry of a table (not the default one).
func (sw *Switch) readTable(ctx context.Context, table *p4cfg.Table) ([]*p4v1.TableEntry, error) {
	rt, _ := sw.current()
	if rt == nil {
		return nil, errors.New("not connected")
	}
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	ch := make(chan *p4v1.Entity, 128)
	var out []*p4v1.TableEntry
	done := make(chan struct{})
	go func() {
		defer close(done)
		for e := range ch {
			if te := e.GetTableEntry(); te != nil && !te.GetIsDefaultAction() {
				out = append(out, te)
			}
		}
	}()
	err := rt.ReadEntityWildcard(ctx, &p4v1.Entity{Entity: &p4v1.Entity_TableEntry{
		TableEntry: &p4v1.TableEntry{TableId: table.GetPreamble().GetId()}}}, ch)
	<-done
	return out, err
}

// matchKey identifies an entry by its match fields and priority, independent
// of how the switch encodes the values.
func matchKey(te *p4v1.TableEntry) string {
	ms := append([]*p4v1.FieldMatch(nil), te.GetMatch()...)
	sort.Slice(ms, func(i, j int) bool { return ms[i].GetFieldId() < ms[j].GetFieldId() })
	var b strings.Builder
	fmt.Fprintf(&b, "p%d", te.GetPriority())
	for _, m := range ms {
		fmt.Fprintf(&b, "|%d:", m.GetFieldId())
		switch {
		case m.GetExact() != nil:
			b.WriteString(norm(m.GetExact().GetValue()))
		case m.GetLpm() != nil:
			fmt.Fprintf(&b, "%s/%d", norm(m.GetLpm().GetValue()), m.GetLpm().GetPrefixLen())
		case m.GetTernary() != nil:
			b.WriteString(norm(m.GetTernary().GetValue()) + "&" + norm(m.GetTernary().GetMask()))
		case m.GetRange() != nil:
			b.WriteString(norm(m.GetRange().GetLow()) + "-" + norm(m.GetRange().GetHigh()))
		case m.GetOptional() != nil:
			b.WriteString(norm(m.GetOptional().GetValue()))
		}
	}
	return b.String()
}

func norm(v []byte) string { return new(big.Int).SetBytes(v).Text(16) }

// desiredEntry is an entry the ledger requires, with the certificate it
// comes from.
type desiredEntry struct {
	te   *p4v1.TableEntry
	cert *certs.Cert
}

// reconcile makes thumbprint_table (and sender_cert_table, or trusted_serial
// and cert_block) hold exactly the active certificates.
func (sw *Switch) reconcile(ctx context.Context, active []*certs.Cert) error {
	_, info := sw.current()
	if info == nil {
		return errors.New("not configured")
	}
	tt, err := info.Table(TableThumbprint)
	if err != nil {
		return fmt.Errorf("program without %s: %w", TableThumbprint, err)
	}
	wantThumbs := map[string]desiredEntry{}
	for _, c := range active {
		e, err := info.Build(TableThumbprint, "NoAction", []string{"0x" + c.ThumbprintHex()}, nil, 0)
		if err != nil {
			return err
		}
		te := e.TableEntry()
		wantThumbs[matchKey(te)] = desiredEntry{te, c}
	}
	var nThumbs, nSenders int
	skipped := map[string]string{}
	defer sw.setSkipped(active, skipped)
	serialT, errS := info.Table(TableSerial)
	blockT, errB := info.Table(TableBlock)
	if errS == nil && errB == nil {
		// sender_check_v2: the blocks of a certificate before the serial
		// entry that selects them, and the thumbprint last, so that the
		// installation time of the thumbprint covers all three; on removal
		// the serial entry goes first and the blocks last.
		wantSerials, wantBlocks, err := blockEntries(info, active, skipped)
		if err != nil {
			return err
		}
		if _, err := sw.sync(ctx, blockT, wantBlocks, syncInsert); err != nil {
			return err
		}
		if nSenders, err = sw.sync(ctx, serialT, wantSerials, syncAll); err != nil {
			return err
		}
		if nThumbs, err = sw.sync(ctx, tt, wantThumbs, syncAll); err != nil {
			return err
		}
		if _, err := sw.sync(ctx, blockT, wantBlocks, syncDelete); err != nil {
			return err
		}
	} else {
		if nThumbs, err = sw.sync(ctx, tt, wantThumbs, syncAll); err != nil {
			return err
		}
		if st, err := info.Table(TableSender); err == nil {
			var fields []string
			for _, f := range st.GetMatchFields() {
				fields = append(fields, f.GetName())
			}
			want := map[string]desiredEntry{}
			for _, c := range active {
				tokens, err := certs.LadderTokens(c.DER, fields)
				if err != nil {
					skipped[c.IDHex()] = err.Error()
					continue
				}
				e, err := info.Build(TableSender, "NoAction", tokens, nil, 0)
				if err != nil {
					return err
				}
				te := e.TableEntry()
				want[matchKey(te)] = desiredEntry{te, c}
			}
			if nSenders, err = sw.sync(ctx, st, want, syncAll); err != nil {
				return err
			}
		}
	}
	sw.mu.Lock()
	sw.lastSync, sw.thumbs, sw.senders = time.Now(), nThumbs, nSenders
	sw.mu.Unlock()
	return nil
}

// blockEntries: trusted_serial and cert_block entries of the active
// certificates (skipped: id -> why one is left out). A serial selects one
// certificate only: of two active certificates with the same serial, the one
// issued first on the ledger is installed and the other is skipped (it stays
// untrusted as a sender).
func blockEntries(info *p4rt.Info, active []*certs.Cert, skipped map[string]string) (serials, blocks map[string]desiredEntry, err error) {
	serials, blocks = map[string]desiredEntry{}, map[string]desiredEntry{}
	byKey := map[string]*certs.Cert{}
	for _, c := range active {
		n, value, blks, err := certs.Blocks(c.DER)
		if err != nil {
			skipped[c.IDHex()] = err.Error()
			continue
		}
		k := strconv.Itoa(n) + "/" + value
		if prev, dup := byKey[k]; dup {
			skipped[c.IDHex()] = "serial number already used by the trusted certificate " + prev.ThumbprintHex()
			continue
		}
		byKey[k] = c
		id := strconv.FormatUint(uint64(c.Seq), 10)
		e, err := info.Build(TableSerial, "set_sender", []string{strconv.Itoa(n), "0x" + value},
			[]string{id, strconv.Itoa(len(c.DER))}, 0)
		if err != nil {
			return nil, nil, err
		}
		te := e.TableEntry()
		serials[matchKey(te)] = desiredEntry{te, c}
		for i, b := range blks {
			e, err := info.Build(TableBlock, "set_block", []string{id, strconv.Itoa(i)},
				[]string{"0x" + hex.EncodeToString(b)}, 0)
			if err != nil {
				return nil, nil, err
			}
			te := e.TableEntry()
			blocks[matchKey(te)] = desiredEntry{te, c}
		}
	}
	return serials, blocks, nil
}

// setSkipped records the active certificates the sender check of this
// switch cannot hold, logging each new reason once.
func (sw *Switch) setSkipped(active []*certs.Cert, skipped map[string]string) {
	sw.mu.Lock()
	prev := sw.skipped
	sw.skipped = skipped
	sw.mu.Unlock()
	for _, c := range active {
		reason, ok := skipped[c.IDHex()]
		if !ok || prev[c.IDHex()] == reason {
			continue
		}
		sw.log.Warn("certificate not installable in the sender check", "thumbprint", c.ThumbprintHex(), "reason", reason)
		sw.ctl.record(map[string]any{"type": "table", "switch": sw.cfg.Name, "op": "skip",
			"thumbprint": c.ThumbprintHex(), "id": c.IDHex(), "reason": reason})
	}
}

type syncMode int

const (
	syncAll    syncMode = iota // insert, modify and delete
	syncInsert                 // insert and modify only
	syncDelete                 // delete only
)

// sync inserts the missing entries of want, modifies those with another
// action and deletes the others (as mode allows); it returns the entries in
// the table afterwards.
func (sw *Switch) sync(ctx context.Context, table *p4cfg.Table, want map[string]desiredEntry, mode syncMode) (int, error) {
	have, err := sw.readTable(ctx, table)
	if err != nil {
		return 0, fmt.Errorf("read %s: %w", table.GetPreamble().GetName(), err)
	}
	present := map[string]*p4v1.TableEntry{}
	for _, te := range have {
		present[matchKey(te)] = te
	}
	var updates []*p4v1.Update
	certOf := map[*p4v1.Update]*certs.Cert{}
	keys := make([]string, 0, len(want))
	for k := range want {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	for _, k := range keys {
		if mode == syncDelete {
			break
		}
		p, ok := present[k]
		var u *p4v1.Update
		switch {
		case !ok:
			u = update(p4v1.Update_INSERT, want[k].te)
		case actionKey(p) != actionKey(want[k].te):
			u = update(p4v1.Update_MODIFY, want[k].te)
		default:
			continue
		}
		certOf[u] = want[k].cert
		updates = append(updates, u)
	}
	for k, te := range present {
		if _, ok := want[k]; !ok && mode != syncInsert {
			updates = append(updates, update(p4v1.Update_DELETE, te))
		}
	}
	if len(updates) == 0 {
		return len(have), nil
	}
	done, err := sw.writeEach(ctx, updates)
	now := time.Now()
	tname := table.GetPreamble().GetName()
	tname = tname[strings.LastIndex(tname, ".")+1:]
	if tname == TableBlock {
		// up to 16 entries per certificate: one record per sync
		ops := map[string]int{}
		for _, u := range done {
			ops[strings.ToLower(u.GetType().String())]++
		}
		if len(ops) > 0 {
			sw.ctl.record(map[string]any{"type": "table", "switch": sw.cfg.Name, "table": tname, "op": "sync", "updates": ops})
		}
	}
	for _, u := range done {
		if tname == TableBlock {
			break
		}
		te := u.GetEntity().GetTableEntry()
		rec := map[string]any{"type": "table", "switch": sw.cfg.Name, "table": tname,
			"op": strings.ToLower(u.GetType().String())}
		if tname == TableThumbprint && len(te.GetMatch()) == 1 {
			th := fmt.Sprintf("%040x", new(big.Int).SetBytes(te.GetMatch()[0].GetExact().GetValue()))
			rec["thumbprint"] = th
			switch u.GetType() {
			case p4v1.Update_INSERT:
				rec["id"] = sw.ctl.trust.installed(sw.cfg.Name, th, now)
			case p4v1.Update_DELETE:
				rec["id"] = sw.ctl.trust.removed(sw.cfg.Name, th, now)
			}
		} else if c := certOf[u]; c != nil {
			rec["thumbprint"], rec["id"] = c.ThumbprintHex(), c.IDHex()
		}
		sw.ctl.record(rec)
	}
	n := len(have)
	for _, u := range done {
		switch u.GetType() {
		case p4v1.Update_INSERT:
			n++
		case p4v1.Update_DELETE:
			n--
		}
	}
	return n, err
}

// actionKey identifies the action of an entry and its parameter values.
func actionKey(te *p4v1.TableEntry) string {
	a := te.GetAction().GetAction()
	ps := append([]*p4v1.Action_Param(nil), a.GetParams()...)
	sort.Slice(ps, func(i, j int) bool { return ps[i].GetParamId() < ps[j].GetParamId() })
	var b strings.Builder
	fmt.Fprintf(&b, "a%d", a.GetActionId())
	for _, p := range ps {
		fmt.Fprintf(&b, "|%d:%s", p.GetParamId(), norm(p.GetValue()))
	}
	return b.String()
}

// ---------------------------------------------------------------------
// GUI operations

// TableView is a table and its entries, for the GUI.
type TableView struct {
	Name    string      `json:"name"`
	Managed bool        `json:"managed"` // filled from the ledger
	Size    int64       `json:"size"`
	Keys    []string    `json:"keys"`
	Actions []string    `json:"actions"`
	Entries []EntryView `json:"entries"`
	Error   string      `json:"error,omitempty"`
	params  map[string][]string
}

type EntryView struct {
	p4rt.Description
	Priority int32  `json:"priority,omitempty"`
	Ref      string `json:"ref"` // opaque reference for DeleteEntry
}

// ActionParams: action -> parameter names, for the add-entry form.
func (t TableView) ActionParams() map[string][]string { return t.params }

func managed(name string) bool {
	return name == TableThumbprint || name == TableSender || name == TableSerial || name == TableBlock
}

// Tables reads every table of the program.
func (sw *Switch) Tables(ctx context.Context) ([]TableView, error) {
	_, info := sw.current()
	if info == nil {
		return nil, errors.New("not configured")
	}
	var out []TableView
	for _, t := range info.P.GetTables() {
		name := t.GetPreamble().GetName()
		short := name[strings.LastIndex(name, ".")+1:]
		v := TableView{Name: short, Managed: managed(short), Size: t.GetSize(), params: map[string][]string{}}
		for _, f := range t.GetMatchFields() {
			v.Keys = append(v.Keys, fmt.Sprintf("%s (%s, %d bit)", f.GetName(),
				strings.ToLower(f.GetMatchType().String()), f.GetBitwidth()))
		}
		for _, ref := range t.GetActionRefs() {
			for _, a := range info.P.GetActions() {
				if a.GetPreamble().GetId() == ref.GetId() && ref.GetScope() != p4cfg.ActionRef_DEFAULT_ONLY {
					an := a.GetPreamble().GetName()
					an = an[strings.LastIndex(an, ".")+1:]
					v.Actions = append(v.Actions, an)
					for _, p := range a.GetParams() {
						v.params[an] = append(v.params[an], fmt.Sprintf("%s (%d bit)", p.GetName(), p.GetBitwidth()))
					}
				}
			}
		}
		entries, err := sw.readTable(ctx, t)
		if err != nil {
			v.Error = err.Error()
		}
		for _, te := range entries {
			v.Entries = append(v.Entries, EntryView{Description: info.Describe(te), Priority: te.GetPriority(), Ref: entryRef(te)})
		}
		out = append(out, v)
	}
	return out, nil
}

// AddEntry: table_add from the GUI (not on the ledger-managed tables).
func (sw *Switch) AddEntry(ctx context.Context, table, action string, match, params []string, priority int) error {
	_, info := sw.current()
	if info == nil {
		return errors.New("not configured")
	}
	if managed(table) {
		return fmt.Errorf("%s is filled from the ledger: issue or revoke the certificate instead", table)
	}
	e, err := info.Build(table, action, match, params, priority)
	if err != nil {
		return err
	}
	err = sw.write(ctx, update(p4v1.Update_INSERT, e.TableEntry()))
	if err == nil {
		sw.ctl.record(map[string]any{"type": "table", "switch": sw.cfg.Name, "table": table, "op": "insert",
			"source": "gui", "match": match, "action": action, "params": params})
	}
	return err
}

// DeleteEntry deletes the entry of ref (from Tables).
func (sw *Switch) DeleteEntry(ctx context.Context, table, ref string) error {
	if managed(table) {
		return fmt.Errorf("%s is filled from the ledger: revoke the certificate instead", table)
	}
	b, err := base64.RawURLEncoding.DecodeString(ref)
	if err != nil {
		return errors.New("bad entry reference")
	}
	te := &p4v1.TableEntry{}
	if err := proto.Unmarshal(b, te); err != nil {
		return errors.New("bad entry reference")
	}
	_, info := sw.current()
	if info == nil {
		return errors.New("not configured")
	}
	if fullName(info, table) == "" {
		return fmt.Errorf("no table %s", table)
	}
	t, _ := info.Table(table)
	if te.GetTableId() != t.GetPreamble().GetId() {
		return errors.New("entry reference of another table")
	}
	err = sw.write(ctx, update(p4v1.Update_DELETE, te))
	if err == nil {
		sw.ctl.record(map[string]any{"type": "table", "switch": sw.cfg.Name, "table": table, "op": "delete",
			"source": "gui", "entry": hex.EncodeToString(b)})
	}
	return err
}

func entryRef(te *p4v1.TableEntry) string {
	key := &p4v1.TableEntry{TableId: te.GetTableId(), Match: te.GetMatch(), Priority: te.GetPriority()}
	b, _ := proto.Marshal(key)
	return base64.RawURLEncoding.EncodeToString(b)
}

// Counters reads pkiota_events (index -> packets), if the program has it.
func (sw *Switch) Counters(ctx context.Context) (map[int64]int64, error) {
	rt, info := sw.current()
	if rt == nil || info == nil {
		return nil, errors.New("not connected")
	}
	c, err := info.Counter(CounterEvents)
	if err != nil {
		return nil, nil
	}
	ctx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	ch := make(chan *p4v1.Entity, 64)
	out := map[int64]int64{}
	done := make(chan struct{})
	go func() {
		defer close(done)
		for e := range ch {
			if ce := e.GetCounterEntry(); ce != nil {
				out[ce.GetIndex().GetIndex()] = ce.GetData().GetPacketCount()
			}
		}
	}()
	err = rt.ReadEntityWildcard(ctx, &p4v1.Entity{Entity: &p4v1.Entity_CounterEntry{
		CounterEntry: &p4v1.CounterEntry{CounterId: c.GetPreamble().GetId()}}}, ch)
	<-done
	return out, err
}

func errString(err error) string {
	if err == nil {
		return ""
	}
	return err.Error()
}

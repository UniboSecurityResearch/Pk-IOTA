package gui

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
	"time"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/config"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/ctl"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/testutil"
)

func setup(t *testing.T, gui string) (*httptest.Server, *ctl.Controller, *testutil.FakeSwitch) {
	t.Helper()
	dir := t.TempDir()
	p4info, _ := filepath.Abs("../testdata/pkiota.p4info.txtpb")
	prog := filepath.Join(dir, "prog.json")
	os.WriteFile(prog, []byte("{}"), 0o644)
	der := testutil.Cert(t, "opcua-server", time.Now().Add(-time.Minute), time.Now().Add(time.Hour), 0)
	ledgerFile := filepath.Join(dir, "ledger.jsonl")
	os.WriteFile(ledgerFile, []byte(fmt.Sprintf(`{"op":"issue","der":"%s","not_after":%d}`+"\n",
		base64.StdEncoding.EncodeToString(der), time.Now().Add(time.Hour).Unix())), 0o644)
	topo := filepath.Join(dir, "topo.json")
	os.WriteFile(topo, []byte(`{"hosts":{"h1":{},"h2":{}},"switches":["s1"],"links":[["h1","s1-p1"],["h2","s1-p2"]]}`), 0o644)
	f := testutil.StartFakeSwitch(t, "127.0.0.1:0")
	t.Cleanup(f.Stop)
	cfg, err := config.Parse([]byte(fmt.Sprintf(`
gui: {listen: "127.0.0.1:0", topology: %q %s}
ledger: {backend: file, poll: 30ms, file: {path: %q}}
switches:
  - {name: s1, address: %q, json: %q, p4info: %q}
`, topo, gui, ledgerFile, f.Addr, prog, p4info)))
	if err != nil {
		t.Fatal(err)
	}
	log := slog.New(slog.NewTextHandler(io.Discard, nil))
	c, err := ctl.New(cfg, log)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() { defer close(done); c.Run(ctx) }()
	t.Cleanup(func() { cancel(); <-done })
	s, err := New(cfg.GUI, c, log)
	if err != nil {
		t.Fatal(err)
	}
	srv := httptest.NewServer(s.Handler())
	t.Cleanup(srv.Close)
	testutil.Eventually(t, 10*time.Second, "certificate installed", func() bool {
		st := c.State(context.Background())
		return len(st.Switches) == 1 && st.Switches[0].Thumbprints == 1
	})
	return srv, c, f
}

func get(t *testing.T, client *http.Client, u string) (int, string) {
	t.Helper()
	resp, err := client.Get(u)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(resp.Body)
	return resp.StatusCode, string(b)
}

var noRedirect = &http.Client{CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}

func TestPagesAndAPI(t *testing.T) {
	srv, _, f := setup(t, "")
	for path, want := range map[string]string{
		"/":                          "Switch s1",
		"/pkiota":                    "opcua-server",
		"/topology":                  "vis-network",
		"/web/css/bootstrap.min.css": "bootstrap",
		"/getTopologyData":           `"Switch s1"`,
		"/getRules?switch=s1":        "thumbprint_table",
		"/healthz":                   "ok",
	} {
		code, body := get(t, http.DefaultClient, srv.URL+path)
		if code != 200 || !strings.Contains(body, want) {
			t.Errorf("%s: %d, missing %q", path, code, want)
		}
	}
	_, body := get(t, http.DefaultClient, srv.URL+"/api/state")
	var st ctl.State
	if err := json.Unmarshal([]byte(body), &st); err != nil {
		t.Fatal(err)
	}
	if st.Active != 1 || len(st.Certs) != 1 || st.Certs[0].Status != ctl.Active || !st.Switches[0].Ready ||
		!st.Switches[0].SenderCheck || st.Ledger.Backend != "file" {
		t.Fatalf("state %+v", st)
	}
	if code, _ := get(t, http.DefaultClient, srv.URL+"/getRules?switch=nope"); code != 404 {
		t.Fatalf("unknown switch: %d", code)
	}

	// adding a rule needs the form token
	_, page := get(t, http.DefaultClient, srv.URL+"/")
	m := regexp.MustCompile(`name='csrf' value='([0-9a-f]+)'`).FindStringSubmatch(page)
	if m == nil {
		t.Fatal("no csrf token in the page")
	}
	form := url.Values{"switch": {"s1"}, "table": {"dmac_forward"}, "action": {"forward_to_port"},
		"match": {"00:00:00:00:00:05"}, "params": {"2"}}
	resp, _ := noRedirect.PostForm(srv.URL+"/rules/add", form)
	if loc := resp.Header.Get("Location"); !strings.Contains(loc, "err=") {
		t.Fatalf("add without token: %s", loc)
	}
	form.Set("csrf", m[1])
	resp, _ = noRedirect.PostForm(srv.URL+"/rules/add", form)
	if loc := resp.Header.Get("Location"); !strings.Contains(loc, "ok=") {
		t.Fatalf("add: %s", loc)
	}
	if n := len(f.Entries(33554434)); n != 1 {
		t.Fatalf("%d dmac entries", n)
	}
	// the ledger-managed table cannot be changed from the GUI
	form.Set("table", "thumbprint_table")
	form.Set("action", "NoAction")
	form.Set("match", "0x1234")
	form.Set("params", "")
	resp, _ = noRedirect.PostForm(srv.URL+"/rules/add", form)
	if loc := resp.Header.Get("Location"); !strings.Contains(loc, "err=") {
		t.Fatalf("manual thumbprint: %s", loc)
	}
	// XSS: messages are escaped
	_, body = get(t, http.DefaultClient, srv.URL+"/?err=%3Cscript%3Ealert(1)%3C/script%3E")
	if strings.Contains(body, "<script>alert(1)") {
		t.Fatal("unescaped message")
	}
}

func TestAuthAndReadOnly(t *testing.T) {
	srv, _, _ := setup(t, ", user: admin, password: s3cret, read_only: true")
	if code, _ := get(t, http.DefaultClient, srv.URL+"/api/state"); code != 401 {
		t.Fatalf("no credentials: %d", code)
	}
	req, _ := http.NewRequest("GET", srv.URL+"/api/state", nil)
	req.SetBasicAuth("admin", "wrong")
	if resp, _ := http.DefaultClient.Do(req); resp.StatusCode != 401 {
		t.Fatalf("wrong password: %d", resp.StatusCode)
	}
	req.SetBasicAuth("admin", "s3cret")
	resp, err := http.DefaultClient.Do(req)
	if err != nil || resp.StatusCode != 200 {
		t.Fatalf("right password: %v %v", resp.StatusCode, err)
	}
	req, _ = http.NewRequest("POST", srv.URL+"/rules/add", strings.NewReader("switch=s1"))
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	req.SetBasicAuth("admin", "s3cret")
	resp, _ = noRedirect.Do(req)
	if loc := resp.Header.Get("Location"); !strings.Contains(loc, "read-only") {
		t.Fatalf("read-only GUI accepted a change: %s", loc)
	}
}

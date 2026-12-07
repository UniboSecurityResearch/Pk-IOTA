// Package gui serves the controller web GUI and JSON API. Pages, style and
// assets come from the GUI of the UniboSecurityResearch p4runtime-go-client
// controller (pkg/server, KatharaP4AAS version), extended to several switches
// and to the Pk-IOTA ledger state.
package gui

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"embed"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"html/template"
	"io/fs"
	"log/slog"
	"net"
	"net/http"
	"net/url"
	"os"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/config"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/ctl"
)

//go:embed templates/*.html
var templatesFS embed.FS

//go:embed web
var webFS embed.FS

type Server struct {
	cfg  config.GUI
	ctl  *ctl.Controller
	log  *slog.Logger
	tmpl *template.Template
	csrf string
}

func New(cfg config.GUI, c *ctl.Controller, log *slog.Logger) (*Server, error) {
	tok := make([]byte, 16)
	if _, err := rand.Read(tok); err != nil {
		return nil, err
	}
	t, err := template.New("").Funcs(funcs).ParseFS(templatesFS, "templates/*.html")
	if err != nil {
		return nil, err
	}
	return &Server{cfg: cfg, ctl: c, log: log, tmpl: t, csrf: hex.EncodeToString(tok)}, nil
}

var funcs = template.FuncMap{
	"short": func(s string) string {
		if len(s) > 16 {
			return s[:8] + "…" + s[len(s)-6:]
		}
		return s
	},
	"tm": func(t time.Time) string {
		if t.IsZero() {
			return "-"
		}
		return t.Local().Format("2006-01-02 15:04:05.000")
	},
	"join": strings.Join,
	"statusClass": func(s ctl.CertStatus) string {
		switch s {
		case ctl.Active:
			return "success"
		case ctl.Revoked, ctl.Rejected:
			return "danger"
		case ctl.Expired:
			return "secondary"
		}
		return "warning"
	},
	"sortedKeys": func(m map[string]time.Time) []string {
		keys := make([]string, 0, len(m))
		for k := range m {
			keys = append(keys, k)
		}
		sort.Strings(keys)
		return keys
	},
	"sortedCounters": func(m map[string]int64) []string {
		keys := make([]string, 0, len(m))
		for k := range m {
			keys = append(keys, k)
		}
		sort.Strings(keys)
		return keys
	},
}

func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()
	web, _ := fs.Sub(webFS, "web")
	mux.Handle("GET /web/", http.StripPrefix("/web/", http.FileServer(http.FS(web))))
	mux.HandleFunc("GET /{$}", s.index)
	mux.HandleFunc("GET /pkiota", s.pkiota)
	mux.HandleFunc("GET /topology", s.topology)
	mux.HandleFunc("GET /getTopologyData", s.topologyData)
	mux.HandleFunc("POST /rules/add", s.addRule)
	mux.HandleFunc("POST /rules/delete", s.deleteRule)
	// JSON API
	mux.HandleFunc("GET /api/state", s.apiState)
	mux.HandleFunc("GET /api/certs", s.apiCerts)
	mux.HandleFunc("GET /api/switches", s.apiSwitches)
	mux.HandleFunc("GET /api/ledger", s.apiLedger)
	mux.HandleFunc("GET /api/events", s.apiEvents)
	mux.HandleFunc("GET /api/tables", s.apiTables)
	// endpoints of the p4runtime-go-client GUI
	mux.HandleFunc("GET /getRules", s.apiTables)
	mux.HandleFunc("GET /getCounters", s.apiCounters)
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) { w.Write([]byte("ok\n")) })
	return s.auth(mux)
}

func (s *Server) auth(next http.Handler) http.Handler {
	if s.cfg.User == "" {
		return next
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		u, p, ok := r.BasicAuth()
		if !ok || subtle.ConstantTimeCompare([]byte(u), []byte(s.cfg.User)) != 1 ||
			subtle.ConstantTimeCompare([]byte(p), []byte(s.cfg.Password)) != 1 {
			w.Header().Set("WWW-Authenticate", `Basic realm="Pk-IOTA controller"`)
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		next.ServeHTTP(w, r)
	})
}

// Serve listens until ctx is cancelled.
func (s *Server) Serve(ctx context.Context) error {
	srv := &http.Server{Addr: s.cfg.Listen, Handler: s.Handler(), ReadHeaderTimeout: 10 * time.Second}
	go func() {
		<-ctx.Done()
		sctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		srv.Shutdown(sctx)
	}()
	// A previous instance may still hold the port while it shuts down.
	var l net.Listener
	var err error
	for i := 0; i < 30; i++ {
		if l, err = net.Listen("tcp", s.cfg.Listen); err == nil {
			break
		}
		select {
		case <-ctx.Done():
			return nil
		case <-time.After(time.Second):
		}
	}
	if err != nil {
		return err
	}
	s.log.Info("GUI listening", "address", s.cfg.Listen, "auth", s.cfg.User != "")
	if err := srv.Serve(l); err != nil && !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
}

// ---------------------------------------------------------------------
// Pages

type switchPage struct {
	ctl.SwitchState
	Tables []ctl.TableView
	Error  string
}

type page struct {
	Title    string
	Active   string
	OK, Err  string
	CSRF     string
	ReadOnly bool
	State    ctl.State
	Switches []switchPage
	Events   []map[string]any
}

func (s *Server) page(r *http.Request, title, active string) page {
	return page{Title: title, Active: active, OK: r.URL.Query().Get("ok"), Err: r.URL.Query().Get("err"),
		CSRF: s.csrf, ReadOnly: s.cfg.ReadOnly, State: s.ctl.State(r.Context())}
}

func (s *Server) render(w http.ResponseWriter, name string, p page) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	if err := s.tmpl.ExecuteTemplate(w, name, p); err != nil {
		s.log.Error("template", "name", name, "err", err)
	}
}

func (s *Server) index(w http.ResponseWriter, r *http.Request) {
	p := s.page(r, "Switches", "home")
	for _, st := range p.State.Switches {
		sp := switchPage{SwitchState: st}
		if sw, err := s.ctl.Switch(st.Name); err == nil && st.Ready {
			if sp.Tables, err = sw.Tables(r.Context()); err != nil {
				sp.Error = err.Error()
			}
		}
		p.Switches = append(p.Switches, sp)
	}
	s.render(w, "index.html", p)
}

func (s *Server) pkiota(w http.ResponseWriter, r *http.Request) {
	p := s.page(r, "Pk-IOTA", "pkiota")
	recent := s.ctl.Recent()
	for i := len(recent) - 1; i >= 0 && len(p.Events) < 100; i-- {
		var m map[string]any
		if json.Unmarshal(recent[i], &m) == nil {
			p.Events = append(p.Events, m)
		}
	}
	s.render(w, "pkiota.html", p)
}

func (s *Server) topology(w http.ResponseWriter, r *http.Request) {
	s.render(w, "topology.html", s.page(r, "Topology", "topology"))
}

func (s *Server) back(w http.ResponseWriter, r *http.Request, err error, ok string) {
	q := url.Values{}
	if err != nil {
		q.Set("err", err.Error())
	} else {
		q.Set("ok", ok)
	}
	http.Redirect(w, r, "/?"+q.Encode(), http.StatusSeeOther)
}

func (s *Server) checkPost(r *http.Request) error {
	if s.cfg.ReadOnly {
		return errors.New("the GUI is read-only")
	}
	if err := r.ParseForm(); err != nil {
		return err
	}
	if subtle.ConstantTimeCompare([]byte(r.PostFormValue("csrf")), []byte(s.csrf)) != 1 {
		return errors.New("invalid form token: reload the page")
	}
	return nil
}

func (s *Server) addRule(w http.ResponseWriter, r *http.Request) {
	if err := s.checkPost(r); err != nil {
		s.back(w, r, err, "")
		return
	}
	sw, err := s.ctl.Switch(r.PostFormValue("switch"))
	if err != nil {
		s.back(w, r, err, "")
		return
	}
	prio := 0
	if p := strings.TrimSpace(r.PostFormValue("priority")); p != "" {
		if prio, err = strconv.Atoi(p); err != nil {
			s.back(w, r, fmt.Errorf("priority: %w", err), "")
			return
		}
	}
	table, action := r.PostFormValue("table"), r.PostFormValue("action")
	match := strings.Fields(r.PostFormValue("match"))
	params := strings.Fields(r.PostFormValue("params"))
	err = sw.AddEntry(r.Context(), table, action, match, params, prio)
	s.back(w, r, err, fmt.Sprintf("%s: entry added to %s", sw.Name(), table))
}

func (s *Server) deleteRule(w http.ResponseWriter, r *http.Request) {
	if err := s.checkPost(r); err != nil {
		s.back(w, r, err, "")
		return
	}
	sw, err := s.ctl.Switch(r.PostFormValue("switch"))
	if err != nil {
		s.back(w, r, err, "")
		return
	}
	table := r.PostFormValue("table")
	err = sw.DeleteEntry(r.Context(), table, r.PostFormValue("ref"))
	s.back(w, r, err, fmt.Sprintf("%s: entry deleted from %s", sw.Name(), table))
}

// ---------------------------------------------------------------------
// Topology (format of the p4runtime-go-client GUI)

type node struct {
	ID    int    `json:"id"`
	Label string `json:"label"`
	Group string `json:"group"`
}

type edge struct {
	From int `json:"from"`
	To   int `json:"to"`
}

func (s *Server) topologyData(w http.ResponseWriter, r *http.Request) {
	var topo struct {
		Hosts    map[string]json.RawMessage `json:"hosts"`
		Switches []string                   `json:"switches"`
		Links    [][]string                 `json:"links"`
	}
	if s.cfg.Topology != "" {
		b, err := os.ReadFile(s.cfg.Topology)
		if err == nil {
			err = json.Unmarshal(b, &topo)
		}
		if err != nil {
			http.Error(w, "topology: "+err.Error(), http.StatusInternalServerError)
			return
		}
	}
	st := s.ctl.State(r.Context())
	ready := map[string]bool{}
	for _, sw := range st.Switches {
		ready[sw.Name] = sw.Ready
		if !contains(topo.Switches, sw.Name) {
			topo.Switches = append(topo.Switches, sw.Name)
		}
	}
	var nodes []node
	ids := map[string]int{}
	hosts := make([]string, 0, len(topo.Hosts))
	for h := range topo.Hosts {
		hosts = append(hosts, h)
	}
	sort.Strings(hosts)
	for _, h := range hosts {
		ids[h] = len(nodes) + 1
		nodes = append(nodes, node{ids[h], "Host " + h, "hosts"})
	}
	for _, sw := range topo.Switches {
		ids[sw] = len(nodes) + 1
		group, label := "switches", "Switch "+sw
		if !ready[sw] {
			group, label = "switchesUnavailable", label+"\nUNAVAILABLE"
		}
		nodes = append(nodes, node{ids[sw], label, group})
	}
	var edges []edge
	for _, l := range topo.Links {
		if len(l) != 2 {
			continue
		}
		a, b := strings.Split(l[0], "-")[0], strings.Split(l[1], "-")[0]
		if ids[a] != 0 && ids[b] != 0 {
			edges = append(edges, edge{ids[a], ids[b]})
		}
	}
	writeJSON(w, map[string]any{"nodes": nodes, "edges": edges})
}

func contains(xs []string, x string) bool {
	for _, v := range xs {
		if v == x {
			return true
		}
	}
	return false
}

// ---------------------------------------------------------------------
// JSON API

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	enc := json.NewEncoder(w)
	enc.SetIndent("", "  ")
	enc.Encode(v)
}

func (s *Server) apiState(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, s.ctl.State(r.Context()))
}

func (s *Server) apiCerts(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, s.ctl.State(r.Context()).Certs)
}

func (s *Server) apiSwitches(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, s.ctl.State(r.Context()).Switches)
}

func (s *Server) apiLedger(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, s.ctl.State(r.Context()).Ledger)
}

func (s *Server) apiEvents(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, s.ctl.Recent())
}

func (s *Server) apiTables(w http.ResponseWriter, r *http.Request) {
	sw, err := s.ctl.Switch(r.URL.Query().Get("switch"))
	if err != nil {
		http.Error(w, err.Error(), http.StatusNotFound)
		return
	}
	tables, err := sw.Tables(r.Context())
	if err != nil {
		http.Error(w, err.Error(), http.StatusServiceUnavailable)
		return
	}
	writeJSON(w, tables)
}

func (s *Server) apiCounters(w http.ResponseWriter, r *http.Request) {
	sw, err := s.ctl.Switch(r.URL.Query().Get("switch"))
	if err != nil {
		http.Error(w, err.Error(), http.StatusNotFound)
		return
	}
	c, err := sw.Counters(r.Context())
	if err != nil {
		http.Error(w, err.Error(), http.StatusServiceUnavailable)
		return
	}
	writeJSON(w, c)
}

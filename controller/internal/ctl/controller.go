// Package ctl is the Pk-IOTA controller: it reads the certificates issued and
// revoked on the ledger and keeps the thumbprint_table (and, with the
// sender_check program, sender_cert_table) of every switch equal to the
// active certificates, over P4Runtime.
package ctl

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"sync"
	"time"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/certs"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/config"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/ledger"
)

type Controller struct {
	cfg      *config.Config
	log      *slog.Logger
	src      ledger.Source
	trust    *Trust
	switches []*Switch
	started  time.Time

	logMu  sync.Mutex
	logW   *os.File
	recent []json.RawMessage // last records, for the GUI
}

const recentRecords = 1000

func New(cfg *config.Config, log *slog.Logger) (*Controller, error) {
	policy := certs.Policy{}
	if cp := cfg.CertPolicy; !cp.Disabled {
		policy = certs.Policy{MinRSABits: cp.MinRSABits, MaxRSABits: cp.MaxRSABits,
			MinECBits: cp.MinECBits, ForbidSHA1: !cp.AllowSHA1}
	}
	c := &Controller{cfg: cfg, log: log, trust: NewTrust(policy), started: time.Now()}
	switch cfg.Ledger.Backend {
	case "evm":
		c.src = ledger.NewEVM(cfg.Ledger.EVM)
	case "move":
		c.src = ledger.NewMove(cfg.Ledger.Move)
	case "file":
		c.src = ledger.NewFile(cfg.Ledger.File)
	}
	var tlsBase *tls.Config
	if cfg.TLS != nil {
		cert, err := tls.LoadX509KeyPair(cfg.TLS.Cert, cfg.TLS.Key)
		if err != nil {
			return nil, fmt.Errorf("tls: %w", err)
		}
		pem, err := os.ReadFile(cfg.TLS.CA)
		if err != nil {
			return nil, fmt.Errorf("tls: %w", err)
		}
		ca := x509.NewCertPool()
		if !ca.AppendCertsFromPEM(pem) {
			return nil, fmt.Errorf("tls: no certificate in %s", cfg.TLS.CA)
		}
		tlsBase = &tls.Config{Certificates: []tls.Certificate{cert}, RootCAs: ca, MinVersion: tls.VersionTLS12}
	}
	for _, s := range cfg.Switches {
		sw := &Switch{cfg: s, ctl: c, log: log.With("switch", s.Name), kick: make(chan struct{}, 1)}
		if tlsBase != nil {
			sw.tls = tlsBase.Clone()
			sw.tls.ServerName = s.ServerName
		}
		c.switches = append(c.switches, sw)
	}
	if cfg.EventsLog != "" {
		f, err := os.OpenFile(cfg.EventsLog, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o644)
		if err != nil {
			return nil, fmt.Errorf("events_log: %w", err)
		}
		c.logW = f
	}
	return c, nil
}

// Run serves until ctx is cancelled.
func (c *Controller) Run(ctx context.Context) error {
	c.log.Info("Pk-IOTA controller", "name", c.cfg.Name, "ledger", c.cfg.Ledger.Backend,
		"switches", len(c.switches), "tls", c.cfg.TLS != nil)
	var wg sync.WaitGroup
	for _, sw := range c.switches {
		wg.Add(2)
		go func() { defer wg.Done(); sw.run(ctx) }()
		go func() { defer wg.Done(); c.reconcileLoop(ctx, sw) }()
	}
	wg.Add(1)
	go func() { defer wg.Done(); c.ledgerLoop(ctx) }()
	<-ctx.Done()
	wg.Wait()
	if c.logW != nil {
		c.logW.Close()
	}
	return nil
}

// ledgerLoop polls the ledger, updates the trusted set and triggers the
// switches; it also triggers them when a certificate expires or becomes
// valid, and every Resync.
func (c *Controller) ledgerLoop(ctx context.Context) {
	poll := time.NewTicker(c.cfg.Ledger.Poll)
	defer poll.Stop()
	resync := time.NewTicker(c.cfg.Resync)
	defer resync.Stop()
	var lastErr string
	// the switches were last triggered at evaluated: every validity change
	// after it (expiry, notBefore) must trigger them again
	evaluated := time.Now()
	for {
		changed := false
		events, err := c.src.Poll(ctx)
		if err != nil && err.Error() != lastErr && ctx.Err() == nil {
			c.log.Warn("ledger", "err", err)
		}
		lastErr = errString(err)
		for _, ev := range events {
			ch, reason := c.trust.Apply(ev)
			changed = changed || ch
			rec := map[string]any{"type": "ledger", "kind": ev.Kind, "id": fmt.Sprintf("%x", ev.ID),
				"tx": ev.Tx, "block": ev.Block, "index": ev.Index, "sender": ev.Sender,
				"chain_time": ev.ChainTime, "seen_at": ev.SeenAt, "accepted": ch, "note": reason}
			if ev.Kind == ledger.Issue {
				rec["not_after"] = ev.NotAfter
			}
			if th, subject := c.trust.lookup(ev.ID); th != "" {
				rec["thumbprint"], rec["subject"] = th, subject
			}
			c.record(rec)
			c.log.Info("ledger event", "kind", ev.Kind, "id", fmt.Sprintf("%x", ev.ID[:8]), "tx", ev.Tx,
				"accepted", ch, "note", reason)
		}
		// a change that came while the ledger was being polled: the timer
		// below only sees future ones, and a ready poll tick would win the
		// select anyway (a slow RPC delayed the expiry to the next resync)
		if next := c.trust.NextChange(evaluated); !next.IsZero() && !time.Now().Before(next) {
			changed = true
		}
		if changed {
			evaluated = time.Now()
			c.kickAll()
		}
		var expiry <-chan time.Time
		if next := c.trust.NextChange(evaluated); !next.IsZero() {
			expiry = time.After(time.Until(next) + 10*time.Millisecond)
		}
		select {
		case <-ctx.Done():
			return
		case <-poll.C:
		case <-resync.C:
			evaluated = time.Now()
			c.kickAll()
		case <-expiry:
			evaluated = time.Now()
			c.kickAll()
		}
	}
}

func (c *Controller) kickAll() {
	for _, sw := range c.switches {
		sw.trigger()
	}
}

func (c *Controller) reconcileLoop(ctx context.Context, sw *Switch) {
	for {
		select {
		case <-ctx.Done():
			return
		case <-sw.kick:
		}
		if !sw.state().Ready {
			continue
		}
		if err := sw.reconcile(ctx, c.trust.Active(time.Now())); err != nil && ctx.Err() == nil {
			sw.log.Warn("reconcile", "err", err)
			sw.mu.Lock()
			sw.lastErr = err.Error()
			sw.mu.Unlock()
			// retry soon
			go func() {
				select {
				case <-ctx.Done():
				case <-time.After(2 * time.Second):
					sw.trigger()
				}
			}()
		}
	}
}

// record appends a record (with its timestamp) to the events log.
func (c *Controller) record(rec map[string]any) {
	rec["ts"] = time.Now()
	b, err := json.Marshal(rec)
	if err != nil {
		return
	}
	c.logMu.Lock()
	defer c.logMu.Unlock()
	if c.logW != nil {
		c.logW.Write(append(b, '\n'))
	}
	c.recent = append(c.recent, b)
	if len(c.recent) > recentRecords {
		c.recent = c.recent[len(c.recent)-recentRecords:]
	}
}

// ---------------------------------------------------------------------
// Views for the GUI

type State struct {
	Name     string        `json:"name"`
	Started  time.Time     `json:"started"`
	Now      time.Time     `json:"now"`
	Ledger   ledger.Status `json:"ledger"`
	Switches []SwitchState `json:"switches"`
	Certs    []CertRecord  `json:"certs"`
	Active   int           `json:"active"`
}

// CounterNames: reason codes of pkiota_events (testbeds/p4src/README.md).
var CounterNames = map[int64]string{
	0: "00 OPN allowed", 1: "01 OPN denied", 2: "02 OPN pending", 3: "03 malformed",
	4: "04 IPv4 fragment", 5: "05 unsupported L2/L3", 6: "06 denied direction", 7: "07 out of window",
	8: "08 control not alone", 9: "09 sender cert too large", 10: "10 None allowed", 11: "11 None dropped",
	12: "12 Sign allowed", 13: "13 Sign dropped", 14: "14 sender cert untrusted", 15: "15 sender cert split",
	16: "16 untracked payload", 17: "17 flow table full", 18: "18 resubmit limit", 19: "19 unexpected message",
	20: "20 src_guard drop", 21: "21 SYN with data", 22: "22 resubmission", 23: "23 non-OPC UA flow",
	24: "24 bad thumbprint length", 25: "25 untracked pending", 26: "26 sender cert mismatch",
	27: "27 source quota",
}

func (c *Controller) State(ctx context.Context) State {
	now := time.Now()
	s := State{Name: c.cfg.Name, Started: c.started, Now: now, Ledger: c.src.Status(),
		Certs: c.trust.Records(now)}
	for _, r := range s.Certs {
		if r.Status == Active {
			s.Active++
		}
	}
	for _, sw := range c.switches {
		st := sw.state()
		if st.Ready {
			if cnt, err := sw.Counters(ctx); err == nil && len(cnt) > 0 {
				st.Counters = map[string]int64{}
				for i, v := range cnt {
					name, ok := CounterNames[i]
					if !ok {
						name = fmt.Sprintf("%d", i)
					}
					st.Counters[name] = v
				}
			}
		}
		s.Switches = append(s.Switches, st)
	}
	return s
}

// Recent returns the last records of the events log (oldest first).
func (c *Controller) Recent() []json.RawMessage {
	c.logMu.Lock()
	defer c.logMu.Unlock()
	return append([]json.RawMessage(nil), c.recent...)
}

func (c *Controller) Switch(name string) (*Switch, error) {
	for _, sw := range c.switches {
		if sw.cfg.Name == name {
			return sw, nil
		}
	}
	return nil, errors.New("no switch " + name)
}

func (c *Controller) Switches() []*Switch { return c.switches }

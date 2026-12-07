package ctl

import (
	"encoding/hex"
	"sort"
	"sync"
	"time"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/certs"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/ledger"
)

type CertStatus string

const (
	Active   CertStatus = "active"
	Pending  CertStatus = "not yet valid"
	Expired  CertStatus = "expired"
	Revoked  CertStatus = "revoked"
	Rejected CertStatus = "rejected"
)

// CertRecord is what the ledger says about one certificate (one registry
// key), and where its thumbprint is installed.
type CertRecord struct {
	ID         string     `json:"id"` // SHA-256 of the DER, hex
	Thumbprint string     `json:"thumbprint,omitempty"`
	Subject    string     `json:"subject,omitempty"`
	DERSize    int        `json:"der_size,omitempty"`
	NotBefore  time.Time  `json:"not_before"`
	NotAfter   time.Time  `json:"not_after"` // min(certificate, ledger)
	Status     CertStatus `json:"status"`
	Error      string     `json:"error,omitempty"`
	Issued     *EventRef  `json:"issued,omitempty"`
	Revoked    *EventRef  `json:"revoked,omitempty"`
	// Per switch: when the thumbprint was installed / removed.
	Installed map[string]time.Time `json:"installed,omitempty"`
	Removed   map[string]time.Time `json:"removed,omitempty"`

	cert   *certs.Cert
	order  int
	reject bool
}

// EventRef locates a ledger event.
type EventRef struct {
	Tx        string    `json:"tx"`
	Block     uint64    `json:"block"`
	Index     uint64    `json:"index"`
	Sender    string    `json:"sender,omitempty"`
	ChainTime time.Time `json:"chain_time"`
	SeenAt    time.Time `json:"seen_at"`
}

func refOf(ev ledger.Event) *EventRef {
	return &EventRef{Tx: ev.Tx, Block: ev.Block, Index: ev.Index, Sender: ev.Sender,
		ChainTime: ev.ChainTime, SeenAt: ev.SeenAt}
}

// Trust is the trusted set built from the ledger events.
type Trust struct {
	mu     sync.Mutex
	byID   map[[32]byte]*CertRecord
	n      int
	policy certs.Policy
}

// NewTrust: issued certificates that do not satisfy policy are rejected.
func NewTrust(policy certs.Policy) *Trust {
	return &Trust{byID: map[[32]byte]*CertRecord{}, policy: policy}
}

// Apply records a ledger event. changed: the trusted set may have changed.
// A rejected issuance returns its reason.
func (t *Trust) Apply(ev ledger.Event) (changed bool, reason string) {
	t.mu.Lock()
	defer t.mu.Unlock()
	r, ok := t.byID[ev.ID]
	switch ev.Kind {
	case ledger.Issue:
		if ok {
			if r.Revoked != nil {
				return false, "issuance of a revoked certificate ignored (revocation is final)"
			}
			return false, "certificate already issued"
		}
		r = t.add(ev.ID)
		r.Issued = refOf(ev)
		c, err := certs.Parse(ev.DER)
		var perr error
		if err == nil {
			perr = t.policy.Check(c)
		}
		switch {
		case err != nil:
			r.reject, r.Error = true, "invalid certificate: "+err.Error()
		case c.ID != ev.ID:
			r.reject, r.Error = true, "registry key is not the SHA-256 of the DER"
		case perr != nil:
			r.reject, r.Error = true, "certificate policy: "+perr.Error()
			r.Thumbprint, r.Subject, r.DERSize = c.ThumbprintHex(), c.Subject, len(c.DER)
		default:
			c.Seq = uint32(r.order + 1)
			r.cert = c
			r.Thumbprint, r.Subject, r.DERSize = c.ThumbprintHex(), c.Subject, len(c.DER)
			r.NotBefore, r.NotAfter = c.NotBefore, c.NotAfter
			if !ev.NotAfter.IsZero() && ev.NotAfter.Before(r.NotAfter) {
				r.NotAfter = ev.NotAfter
			}
		}
		return r.cert != nil, r.Error
	case ledger.Revoke:
		if !ok {
			r = t.add(ev.ID)
			r.Error = "revocation of a certificate never issued"
		}
		if r.Revoked != nil {
			return false, "already revoked"
		}
		r.Revoked = refOf(ev)
		return r.cert != nil, ""
	case ledger.AdminChange:
		return false, "administrator is now " + ev.Sender
	}
	return false, "unknown event"
}

func (t *Trust) add(id [32]byte) *CertRecord {
	r := &CertRecord{ID: hex.EncodeToString(id[:]), order: t.n,
		Installed: map[string]time.Time{}, Removed: map[string]time.Time{}}
	t.n++
	t.byID[id] = r
	return r
}

func (r *CertRecord) status(now time.Time) CertStatus {
	switch {
	case r.reject || (r.cert == nil && r.Revoked == nil):
		return Rejected
	case r.Revoked != nil:
		return Revoked
	case now.Before(r.NotBefore):
		return Pending
	case !now.Before(r.NotAfter):
		return Expired
	}
	return Active
}

// Active returns the certificates the switches must trust at now.
func (t *Trust) Active(now time.Time) []*certs.Cert {
	t.mu.Lock()
	defer t.mu.Unlock()
	var out []*certs.Cert
	for _, r := range t.sorted() {
		if r.status(now) == Active {
			out = append(out, r.cert)
		}
	}
	return out
}

// NextChange: the first time after after at which a certificate becomes
// valid or expires (zero: none).
func (t *Trust) NextChange(after time.Time) time.Time {
	t.mu.Lock()
	defer t.mu.Unlock()
	var next time.Time
	consider := func(x time.Time) {
		if x.After(after) && (next.IsZero() || x.Before(next)) {
			next = x
		}
	}
	for _, r := range t.byID {
		if r.cert != nil && r.Revoked == nil {
			consider(r.NotBefore)
			consider(r.NotAfter)
		}
	}
	return next
}

// Records: copies for the GUI, in ledger order.
func (t *Trust) Records(now time.Time) []CertRecord {
	t.mu.Lock()
	defer t.mu.Unlock()
	var out []CertRecord
	for _, r := range t.sorted() {
		c := *r
		c.Status = r.status(now)
		c.Installed = copyTimes(r.Installed)
		c.Removed = copyTimes(r.Removed)
		out = append(out, c)
	}
	return out
}

func (t *Trust) lookup(id [32]byte) (thumbprint, subject string) {
	t.mu.Lock()
	defer t.mu.Unlock()
	if r, ok := t.byID[id]; ok {
		return r.Thumbprint, r.Subject
	}
	return "", ""
}

// installed / removed record the first time the thumbprint of the
// certificate got into / out of a switch (propagation measurements).
func (t *Trust) installed(sw, thumbprint string, at time.Time) (id string) {
	return t.mark(sw, thumbprint, at, true)
}

func (t *Trust) removed(sw, thumbprint string, at time.Time) (id string) {
	return t.mark(sw, thumbprint, at, false)
}

func (t *Trust) mark(sw, thumbprint string, at time.Time, in bool) string {
	t.mu.Lock()
	defer t.mu.Unlock()
	for _, r := range t.byID {
		if r.Thumbprint != thumbprint {
			continue
		}
		m := r.Removed
		if in {
			m = r.Installed
		}
		if _, ok := m[sw]; !ok {
			m[sw] = at
		}
		return r.ID
	}
	return ""
}

func (t *Trust) sorted() []*CertRecord {
	rs := make([]*CertRecord, 0, len(t.byID))
	for _, r := range t.byID {
		rs = append(rs, r)
	}
	sort.Slice(rs, func(i, j int) bool { return rs[i].order < rs[j].order })
	return rs
}

func copyTimes(m map[string]time.Time) map[string]time.Time {
	c := make(map[string]time.Time, len(m))
	for k, v := range m {
		c[k] = v
	}
	return c
}

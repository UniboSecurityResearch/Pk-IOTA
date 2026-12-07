// Package ledger reads the certificate issuance and revocation events of the
// Pk-IOTA registry: the PkIotaRegistry contract on an EVM chain (L2), the
// pkiota::registry Move package on IOTA (L1), or a JSON lines file (tests).
package ledger

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"sync"
	"sync/atomic"
	"time"
)

type Kind string

const (
	Issue  Kind = "issue"
	Revoke Kind = "revoke"
	// AdminChange: the administrator role moved to Sender (an ownership
	// transfer of the contract, or the AdminCap used by a new address). The
	// controller follows it: later events must come from the new one.
	AdminChange Kind = "admin"
)

// Event is one ledger event, in ledger order.
type Event struct {
	Kind     Kind      `json:"kind"`
	ID       [32]byte  `json:"-"`      // SHA-256 of the DER: the registry key
	DER      []byte    `json:"-"`      // Issue only
	NotAfter time.Time `json:"-"`      // Issue only: expiry stored on the ledger
	Block    uint64    `json:"block"`  // block number / checkpoint (0 if unknown)
	Tx       string    `json:"tx"`     // transaction hash / digest
	Index    uint64    `json:"index"`  // log index / event sequence
	Sender   string    `json:"sender"` // transaction sender, when known
	// ChainTime: block timestamp (EVM) or event timestamp (IOTA); zero if
	// unknown. SeenAt: when the controller read it.
	ChainTime time.Time `json:"chain_time"`
	SeenAt    time.Time `json:"seen_at"`
}

// Status of a source, for the GUI.
type Status struct {
	Backend   string    `json:"backend"`
	Endpoint  string    `json:"endpoint"`
	Registry  string    `json:"registry"` // contract address / package::module
	Position  string    `json:"position"` // last block / cursor read
	Head      uint64    `json:"head"`     // last block seen on the chain
	Events    uint64    `json:"events"`
	Rejected  uint64    `json:"rejected"`
	LastPoll  time.Time `json:"last_poll"`
	LastError string    `json:"last_error,omitempty"`
	// Why the last rejected event was rejected.
	LastRejected string `json:"last_rejected,omitempty"`
	// Administrator whose transactions are accepted, as followed on the
	// ledger (empty: any sender the registry itself accepts).
	Admin string `json:"admin,omitempty"`
}

type Source interface {
	// Poll returns the events after the last ones returned (the first call
	// starts from the configured origin), in ledger order.
	Poll(ctx context.Context) ([]Event, error)
	Status() Status
}

// status is the shared part of the sources' Status.
type status struct {
	mu sync.Mutex
	s  Status
}

func (st *status) get() Status {
	st.mu.Lock()
	defer st.mu.Unlock()
	return st.s
}

func (st *status) update(f func(*Status)) {
	st.mu.Lock()
	defer st.mu.Unlock()
	f(&st.s)
}

func (st *status) reject(reason string) {
	st.update(func(s *Status) { s.Rejected++; s.LastRejected = reason })
}

func (st *status) polled(err error, events int) {
	st.update(func(s *Status) {
		s.LastPoll = time.Now()
		s.Events += uint64(events)
		s.LastError = ""
		if err != nil {
			s.LastError = err.Error()
		}
	})
}

// rpcClient is a minimal JSON-RPC 2.0 client over HTTP.
type rpcClient struct {
	url  string
	http *http.Client
	id   atomic.Uint64
}

func newRPC(url string) *rpcClient {
	return &rpcClient{url: url, http: &http.Client{Timeout: 20 * time.Second}}
}

type rpcError struct {
	Code    int             `json:"code"`
	Message string          `json:"message"`
	Data    json.RawMessage `json:"data"`
}

func (e *rpcError) Error() string { return fmt.Sprintf("rpc error %d: %s", e.Code, e.Message) }

func (c *rpcClient) call(ctx context.Context, method string, result any, params ...any) error {
	if params == nil {
		params = []any{}
	}
	body, err := json.Marshal(map[string]any{
		"jsonrpc": "2.0", "id": c.id.Add(1), "method": method, "params": params,
	})
	if err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.url, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := c.http.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	b, err := io.ReadAll(io.LimitReader(resp.Body, 64<<20))
	if err != nil {
		return err
	}
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("%s: HTTP %s: %.200s", method, resp.Status, b)
	}
	var r struct {
		Result json.RawMessage `json:"result"`
		Error  *rpcError       `json:"error"`
	}
	if err := json.Unmarshal(b, &r); err != nil {
		return fmt.Errorf("%s: %w", method, err)
	}
	if r.Error != nil {
		return fmt.Errorf("%s: %w", method, r.Error)
	}
	if result == nil {
		return nil
	}
	if len(r.Result) == 0 || string(r.Result) == "null" {
		return fmt.Errorf("%s: empty result", method)
	}
	return json.Unmarshal(r.Result, result)
}

var errNoTarget = errors.New("registry address not available yet")

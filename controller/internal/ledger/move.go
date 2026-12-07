package ledger

import (
	"context"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/config"
)

// Move reads the events of the pkiota::registry module (IOTA_src/move) with
// the JSON-RPC event query of IOTA (iotax_queryEvents), in ascending order
// with a cursor.
type Move struct {
	cfg    config.Move
	rpc    *rpcClient
	cursor json.RawMessage // last event id read; nil: from the beginning
	st     status
	admin  string // current administrator; "": any sender
}

func NewMove(cfg config.Move) *Move {
	m := &Move{cfg: cfg, rpc: newRPC(cfg.RPC), admin: cfg.Admin}
	m.st.s = Status{Backend: "move", Endpoint: cfg.RPC, Admin: cfg.Admin}
	return m
}

func (m *Move) Status() Status { return m.st.get() }

type moveEvent struct {
	ID          json.RawMessage `json:"id"`
	PackageID   string          `json:"packageId"`
	Module      string          `json:"transactionModule"`
	Sender      string          `json:"sender"`
	Type        string          `json:"type"`
	ParsedJSON  json.RawMessage `json:"parsedJson"`
	TimestampMs json.RawMessage `json:"timestampMs"`
}

type eventID struct {
	TxDigest string          `json:"txDigest"`
	EventSeq json.RawMessage `json:"eventSeq"`
}

func (m *Move) Poll(ctx context.Context) ([]Event, error) {
	events, err := m.poll(ctx)
	m.st.polled(err, len(events))
	return events, err
}

func (m *Move) poll(ctx context.Context) ([]Event, error) {
	pkg, err := config.ReadValue(m.cfg.Package, m.cfg.PackageFile)
	if err != nil || pkg == "" {
		return nil, errNoTarget
	}
	registry, err := config.ReadValue(m.cfg.Registry, m.cfg.RegistryFile)
	if err != nil {
		return nil, err
	}
	m.st.update(func(s *Status) { s.Registry = pkg + "::" + m.cfg.Module })
	query := map[string]any{"MoveModule": map[string]string{"package": pkg, "module": m.cfg.Module}}
	var out []Event
	for {
		var page struct {
			Data        []moveEvent     `json:"data"`
			NextCursor  json.RawMessage `json:"nextCursor"`
			HasNextPage bool            `json:"hasNextPage"`
		}
		var cursor any
		if m.cursor != nil {
			cursor = m.cursor
		}
		if err := m.rpc.call(ctx, m.cfg.Method, &page, query, cursor, m.cfg.PageSize, false); err != nil {
			return out, err
		}
		for _, raw := range page.Data {
			ev, err := m.decode(raw, pkg, registry)
			if err == nil && ev != nil {
				var change *Event
				if change, err = m.checkAdmin(ctx, ev); change != nil {
					out = append(out, *change)
				}
			}
			if err != nil {
				m.st.reject(err.Error())
			} else if ev != nil {
				out = append(out, *ev)
			}
			m.cursor = raw.ID
		}
		if len(page.NextCursor) > 0 && string(page.NextCursor) != "null" {
			m.cursor = page.NextCursor
		}
		m.st.update(func(s *Status) { s.Position = string(m.cursor) })
		if !page.HasNextPage || len(page.Data) == 0 {
			return out, nil
		}
	}
}

// decode returns nil for events of the module that are not certificate
// events.
func (m *Move) decode(raw moveEvent, pkg, registry string) (*Event, error) {
	typ := raw.Type
	if i := strings.Index(typ, "<"); i >= 0 {
		typ = typ[:i]
	}
	parts := strings.Split(typ, "::")
	if len(parts) != 3 || !sameAddr(parts[0], pkg) || parts[1] != m.cfg.Module {
		return nil, fmt.Errorf("event type %s outside %s::%s", raw.Type, pkg, m.cfg.Module)
	}
	ev := &Event{SeenAt: time.Now(), Sender: raw.Sender}
	switch parts[2] {
	case "CertIssued":
		ev.Kind = Issue
	case "CertRevoked":
		ev.Kind = Revoke
	default:
		return nil, nil
	}
	var id eventID
	if err := json.Unmarshal(raw.ID, &id); err == nil {
		ev.Tx = id.TxDigest
		if seq, err := jsonUint(id.EventSeq); err == nil {
			ev.Index = seq
		}
	}
	if ms, err := jsonUint(raw.TimestampMs); err == nil && ms > 0 {
		ev.ChainTime = time.UnixMilli(int64(ms))
	}
	var f struct {
		Registry   json.RawMessage `json:"registry"`
		Key        json.RawMessage `json:"key"`
		DER        json.RawMessage `json:"der"`
		NotAfterMs json.RawMessage `json:"not_after_ms"`
	}
	if err := json.Unmarshal(raw.ParsedJSON, &f); err != nil {
		return nil, fmt.Errorf("%s: %w", parts[2], err)
	}
	if registry != "" {
		var reg string
		if err := json.Unmarshal(f.Registry, &reg); err != nil || !sameAddr(reg, registry) {
			return nil, fmt.Errorf("%s of registry %s, not %s", parts[2], f.Registry, registry)
		}
	}
	key, err := jsonBytes(f.Key)
	if err != nil || len(key) != 32 {
		return nil, fmt.Errorf("%s: bad key %s", parts[2], f.Key)
	}
	copy(ev.ID[:], key)
	if ev.Kind == Issue {
		if ev.DER, err = jsonBytes(f.DER); err != nil {
			return nil, fmt.Errorf("CertIssued: der: %w", err)
		}
		ms, err := jsonUint(f.NotAfterMs)
		if err != nil {
			return nil, fmt.Errorf("CertIssued: not_after_ms: %w", err)
		}
		ev.NotAfter = time.UnixMilli(int64(ms))
	}
	return ev, nil
}

// checkAdmin accepts ev if it comes from the administrator. An event from
// another address is accepted only if its transaction used the configured
// AdminCap: that address now holds it, and an AdminChange event (returned
// first) makes it the administrator.
func (m *Move) checkAdmin(ctx context.Context, ev *Event) (*Event, error) {
	if m.admin == "" || sameAddr(ev.Sender, m.admin) {
		return nil, nil
	}
	notAdmin := fmt.Errorf("%s %s sent by %s, not by the administrator %s", ev.Kind, ev.Tx, ev.Sender, m.admin)
	capID, err := config.ReadValue(m.cfg.AdminCap, m.cfg.AdminCapFile)
	if err != nil || capID == "" {
		return nil, notAdmin
	}
	used, err := m.usesObject(ctx, ev.Tx, capID)
	if err != nil {
		return nil, fmt.Errorf("%s %s: checking the AdminCap: %w", ev.Kind, ev.Tx, err)
	}
	if !used {
		return nil, notAdmin
	}
	m.admin = ev.Sender
	m.st.update(func(s *Status) { s.Admin = ev.Sender })
	change := &Event{Kind: AdminChange, Tx: ev.Tx, Sender: ev.Sender, ChainTime: ev.ChainTime, SeenAt: ev.SeenAt}
	return change, nil
}

// usesObject: whether transaction digest has object id among its inputs.
func (m *Move) usesObject(ctx context.Context, digest, id string) (bool, error) {
	var tx struct {
		Transaction struct {
			Data struct {
				Transaction struct {
					Inputs []struct {
						ObjectID string `json:"objectId"`
					} `json:"inputs"`
				} `json:"transaction"`
			} `json:"data"`
		} `json:"transaction"`
	}
	if err := m.rpc.call(ctx, "iota_getTransactionBlock", &tx, digest, map[string]bool{"showInput": true}); err != nil {
		return false, err
	}
	for _, in := range tx.Transaction.Data.Transaction.Inputs {
		if in.ObjectID != "" && sameAddr(in.ObjectID, id) {
			return true, nil
		}
	}
	return false, nil
}

// jsonBytes decodes a Move vector<u8> as rendered in JSON: an array of
// numbers, a 0x hex string or a base64 string.
func jsonBytes(raw json.RawMessage) ([]byte, error) {
	var nums []int
	if err := json.Unmarshal(raw, &nums); err == nil {
		b := make([]byte, len(nums))
		for i, n := range nums {
			if n < 0 || n > 255 {
				return nil, fmt.Errorf("byte %d out of range", n)
			}
			b[i] = byte(n)
		}
		return b, nil
	}
	var s string
	if err := json.Unmarshal(raw, &s); err != nil {
		return nil, errors.New("not a byte vector")
	}
	if strings.HasPrefix(s, "0x") {
		return hex.DecodeString(s[2:])
	}
	return base64.StdEncoding.DecodeString(s)
}

// jsonUint decodes a u64 rendered as a number or a decimal string.
func jsonUint(raw json.RawMessage) (uint64, error) {
	var s string
	if err := json.Unmarshal(raw, &s); err == nil {
		return strconv.ParseUint(s, 10, 64)
	}
	var n uint64
	err := json.Unmarshal(raw, &n)
	return n, err
}

// sameAddr compares IOTA addresses / object ids, ignoring case and leading
// zeros (0x2 == 0x000...02).
func sameAddr(a, b string) bool {
	norm := func(s string) string {
		s = strings.ToLower(strings.TrimPrefix(strings.ToLower(s), "0x"))
		return strings.TrimLeft(s, "0")
	}
	return norm(a) == norm(b)
}

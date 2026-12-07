package ledger

import (
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/config"
)

func TestTopics(t *testing.T) {
	// keccak256("Transfer(address,address,uint256)"), a well-known value,
	// checks the hash function.
	if got := topic("Transfer(address,address,uint256)"); got != "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef" {
		t.Fatalf("keccak: %s", got)
	}
	// topics of the logs PkIotaRegistry emitted on anvil (IOTA_src/README.md)
	if TopicIssued != "0x632d34415b145c6b2f5e3873323be595dd5a2d1aeede4cc575cdfbf3eed71842" ||
		TopicRevoked != "0x49f59bec846fd3588d7d4900a9d7698f294a73043ed6c407d5c2cfa90b8b90d7" {
		t.Fatalf("topics %s %s", TopicIssued, TopicRevoked)
	}
}

// abiIssued encodes abi.encode(bytes der, uint64 notAfter).
func abiIssued(der []byte, notAfter uint64) string {
	word := func(n uint64) []byte {
		w := make([]byte, 32)
		binary.BigEndian.PutUint64(w[24:], n)
		return w
	}
	var b []byte
	b = append(b, word(64)...)
	b = append(b, word(notAfter)...)
	b = append(b, word(uint64(len(der)))...)
	padded := make([]byte, (len(der)+31)/32*32)
	copy(padded, der)
	b = append(b, padded...)
	return "0x" + hex.EncodeToString(b)
}

type fakeEVM struct {
	mu       sync.Mutex
	head     uint64
	logs     []evmLog
	from     map[string]string
	getLogs  []map[string]any
	contract string
}

func (f *fakeEVM) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	var req struct {
		ID     any               `json:"id"`
		Method string            `json:"method"`
		Params []json.RawMessage `json:"params"`
	}
	json.NewDecoder(r.Body).Decode(&req)
	f.mu.Lock()
	defer f.mu.Unlock()
	var result any
	switch req.Method {
	case "eth_blockNumber":
		result = hexOf(f.head)
	case "eth_getLogs":
		var q map[string]any
		json.Unmarshal(req.Params[0], &q)
		f.getLogs = append(f.getLogs, q)
		from, _ := hexUint(q["fromBlock"].(string))
		to, _ := hexUint(q["toBlock"].(string))
		out := []evmLog{}
		for _, l := range f.logs {
			b, _ := hexUint(l.BlockNumber)
			if b >= from && b <= to && strings.EqualFold(l.Address, q["address"].(string)) {
				out = append(out, l)
			}
		}
		result = out
	case "eth_getBlockByNumber":
		var b string
		json.Unmarshal(req.Params[0], &b)
		n, _ := hexUint(b)
		result = map[string]string{"timestamp": hexOf(1_700_000_000 + n)}
	case "eth_getTransactionByHash":
		var h string
		json.Unmarshal(req.Params[0], &h)
		result = map[string]string{"from": f.from[h]}
	default:
		json.NewEncoder(w).Encode(map[string]any{"jsonrpc": "2.0", "id": req.ID,
			"error": map[string]any{"code": -32601, "message": "method not found"}})
		return
	}
	json.NewEncoder(w).Encode(map[string]any{"jsonrpc": "2.0", "id": req.ID, "result": result})
}

func (f *fakeEVM) add(block uint64, topics []string, data, tx, from string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.logs = append(f.logs, evmLog{Address: f.contract, Topics: topics, Data: data,
		BlockNumber: hexOf(block), TxHash: tx, LogIndex: "0x0"})
	f.from[tx] = from
	if block > f.head {
		f.head = block
	}
}

func TestEVM(t *testing.T) {
	contract := "0x5fbdb2315678afecb367f032d93f642f64180aa3"
	admin := "0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266"
	f := &fakeEVM{head: 5, from: map[string]string{}, contract: contract}
	srv := httptest.NewServer(f)
	defer srv.Close()

	der := []byte("some DER bytes, any length works for the decoder: 1234567890")
	id := sha256.Sum256(der)
	idTopic := "0x" + hex.EncodeToString(id[:])
	f.add(3, []string{TopicIssued, idTopic}, abiIssued(der, 1_900_000_000), "0xaa", admin)
	f.add(7, []string{TopicRevoked, idTopic}, "0x", "0xbb", admin)
	f.add(8, []string{TopicRevoked, idTopic}, "0x", "0xcc", "0x1111111111111111111111111111111111111111")
	f.head = 6

	e := NewEVM(config.EVM{RPC: srv.URL, Contract: contract, MaxRange: 2, Admin: admin})
	ctx := context.Background()
	evs, err := e.Poll(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if len(evs) != 1 || evs[0].Kind != Issue || evs[0].ID != id || string(evs[0].DER) != string(der) ||
		evs[0].NotAfter.Unix() != 1_900_000_000 || evs[0].Block != 3 || evs[0].Tx != "0xaa" ||
		evs[0].ChainTime.Unix() != 1_700_000_003 || evs[0].Sender != admin {
		t.Fatalf("first poll: %+v", evs)
	}
	// blocks 0..6 read in ranges of 2
	if len(f.getLogs) != 4 {
		t.Fatalf("%d eth_getLogs calls, want 4", len(f.getLogs))
	}
	f.head = 8
	evs, err = e.Poll(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if len(evs) != 1 || evs[0].Kind != Revoke || evs[0].ID != id || evs[0].Tx != "0xbb" {
		t.Fatalf("second poll: %+v", evs)
	}
	if st := e.Status(); st.Rejected != 1 || !strings.Contains(st.LastRejected, "not by the administrator") {
		t.Fatalf("non-admin tx not rejected: %+v", st)
	}
	evs, _ = e.Poll(ctx)
	if len(evs) != 0 {
		t.Fatalf("events read twice: %+v", evs)
	}
}

func TestEVMConfirmationsAndContractFile(t *testing.T) {
	f := &fakeEVM{head: 10, from: map[string]string{}, contract: "0x5fbdb2315678afecb367f032d93f642f64180aa3"}
	srv := httptest.NewServer(f)
	defer srv.Close()
	der := []byte{1, 2, 3}
	id := sha256.Sum256(der)
	f.add(10, []string{TopicIssued, "0x" + hex.EncodeToString(id[:])}, abiIssued(der, 2), "0x01", "")
	file := filepath.Join(t.TempDir(), "contract")
	e := NewEVM(config.EVM{RPC: srv.URL, ContractFile: file, MaxRange: 100, Confirmations: 2})
	if _, err := e.Poll(context.Background()); err != errNoTarget {
		t.Fatalf("no contract file: %v", err)
	}
	os.WriteFile(file, []byte(f.contract+"\n"), 0o644)
	evs, err := e.Poll(context.Background())
	if err != nil || len(evs) != 0 {
		t.Fatalf("block 10 needs 2 confirmations: %v %v", evs, err)
	}
	f.head = 12
	if evs, err = e.Poll(context.Background()); err != nil || len(evs) != 1 {
		t.Fatalf("after confirmations: %v %v", evs, err)
	}
}

func TestDecodeIssuedBounds(t *testing.T) {
	good, _ := hex.DecodeString(strings.TrimPrefix(abiIssued([]byte("abc"), 5), "0x"))
	if der, na, err := decodeIssued(good); err != nil || string(der) != "abc" || na.Unix() != 5 {
		t.Fatalf("%q %v %v", der, na, err)
	}
	bad := append([]byte(nil), good...)
	bad[95] = 200 // der length beyond the data
	if _, _, err := decodeIssued(bad); err == nil {
		t.Fatal("length out of bounds accepted")
	}
	if _, _, err := decodeIssued(good[:64]); err == nil {
		t.Fatal("short data accepted")
	}
}

// Event JSON shaped like the IOTA JSON-RPC (Sui-derived) output.
func moveEventJSON(pkg, typ, sender, tx string, seq int, fields map[string]any) map[string]any {
	return map[string]any{
		"id":                map[string]any{"txDigest": tx, "eventSeq": fmt.Sprint(seq)},
		"packageId":         pkg,
		"transactionModule": "registry",
		"sender":            sender,
		"type":              pkg + "::registry::" + typ,
		"parsedJson":        fields,
		"bcs":               "",
		"timestampMs":       "1700000000123",
	}
}

func TestMove(t *testing.T) {
	pkg := "0x00ab"
	registry := "0xfeed"
	admin := "0xad"
	der := []byte("certificate")
	id := sha256.Sum256(der)
	nums := func(b []byte) []int {
		out := make([]int, len(b))
		for i, x := range b {
			out[i] = int(x)
		}
		return out
	}
	events := []map[string]any{
		moveEventJSON(pkg, "CertIssued", admin, "D1", 0, map[string]any{
			"registry": registry, "key": nums(id[:]), "der": nums(der), "not_after_ms": "1900000000000"}),
		moveEventJSON(pkg, "CertRevoked", admin, "D2", 0, map[string]any{
			"registry": registry, "key": "0x" + hex.EncodeToString(id[:])}),
		moveEventJSON(pkg, "CertRevoked", "0xbad", "D3", 0, map[string]any{
			"registry": registry, "key": base64.StdEncoding.EncodeToString(id[:])}),
		moveEventJSON(pkg, "CertRevoked", admin, "D4", 0, map[string]any{
			"registry": "0xother", "key": nums(id[:])}),
	}
	var calls []json.RawMessage
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ID     any               `json:"id"`
			Method string            `json:"method"`
			Params []json.RawMessage `json:"params"`
		}
		json.NewDecoder(r.Body).Decode(&req)
		if req.Method != "iotax_queryEvents" {
			t.Errorf("method %s", req.Method)
		}
		calls = append(calls, req.Params[1])
		// two events per page
		start := 0
		var cur struct{ TxDigest string }
		if json.Unmarshal(req.Params[1], &cur) == nil && cur.TxDigest != "" {
			start = int(cur.TxDigest[1] - '0') // D<n>: n events read
		}
		end := min(start+2, len(events))
		page := events[start:end]
		var next any
		if len(page) > 0 {
			next = page[len(page)-1]["id"]
		}
		json.NewEncoder(w).Encode(map[string]any{"jsonrpc": "2.0", "id": req.ID, "result": map[string]any{
			"data": page, "nextCursor": next, "hasNextPage": end < len(events)}})
	}))
	defer srv.Close()
	m := NewMove(config.Move{RPC: srv.URL, Package: "0xab", Module: "registry", Registry: registry,
		Admin: admin, Method: "iotax_queryEvents", PageSize: 2})
	evs, err := m.Poll(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if len(evs) != 2 {
		t.Fatalf("%d events, want 2 (admin issue + admin revoke): %+v", len(evs), evs)
	}
	if evs[0].Kind != Issue || evs[0].ID != id || string(evs[0].DER) != "certificate" ||
		evs[0].NotAfter.UnixMilli() != 1_900_000_000_000 || evs[0].ChainTime.UnixMilli() != 1_700_000_000_123 {
		t.Fatalf("issue: %+v", evs[0])
	}
	if evs[1].Kind != Revoke || evs[1].ID != id || evs[1].Tx != "D2" {
		t.Fatalf("revoke: %+v", evs[1])
	}
	if st := m.Status(); st.Rejected != 2 {
		t.Fatalf("rejected %d, want 2 (wrong sender, wrong registry)", st.Rejected)
	}
	// the next poll continues after the last event
	evs, _ = m.Poll(context.Background())
	if len(evs) != 0 {
		t.Fatalf("events read twice: %+v", evs)
	}
	if string(calls[0]) != "null" {
		t.Fatalf("first call cursor %s, want null", calls[0])
	}
}

func TestFile(t *testing.T) {
	path := filepath.Join(t.TempDir(), "ledger.jsonl")
	der := []byte{9, 8, 7}
	id := sha256.Sum256(der)
	line1 := fmt.Sprintf(`{"op":"issue","der":"%s","not_after":1900000000}`, base64.StdEncoding.EncodeToString(der))
	os.WriteFile(path, []byte(line1+"\n"+`{"op":"revoke","id":"0x`), 0o644) // second line incomplete
	f := NewFile(config.File{Path: path})
	evs, err := f.Poll(context.Background())
	if err != nil || len(evs) != 1 || evs[0].Kind != Issue || evs[0].ID != id || evs[0].NotAfter.Unix() != 1_900_000_000 {
		t.Fatalf("%+v %v", evs, err)
	}
	os.WriteFile(path, []byte(line1+"\n"+`{"op":"revoke","id":"0x`+hex.EncodeToString(id[:])+"\"}\n"+"{bad\n"), 0o644)
	evs, err = f.Poll(context.Background())
	if err != nil || len(evs) != 1 || evs[0].Kind != Revoke || evs[0].ID != id {
		t.Fatalf("%+v %v", evs, err)
	}
	if st := f.Status(); st.Rejected != 1 {
		t.Fatalf("bad line not rejected: %+v", st)
	}
	_ = time.Now
}

func TestEVMFollowsOwnership(t *testing.T) {
	contract := "0x5fbdb2315678afecb367f032d93f642f64180aa3"
	admin := "0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266"
	next := "0x70997970c51812dc3a010c7d01b50e0d17dc79c8"
	f := &fakeEVM{head: 1, from: map[string]string{}, contract: contract}
	srv := httptest.NewServer(f)
	defer srv.Close()
	addrTopic := func(a string) string { return "0x000000000000000000000000" + strings.TrimPrefix(a, "0x") }
	der := []byte("certificate of the old administrator")
	der2 := []byte("certificate of the new administrator")
	id, id2 := sha256.Sum256(der), sha256.Sum256(der2)
	f.add(1, []string{TopicOwnership, addrTopic("0x0000000000000000000000000000000000000000"), addrTopic(admin)}, "0x", "0xa0", admin)
	f.add(2, []string{TopicIssued, "0x" + hex.EncodeToString(id[:])}, abiIssued(der, 1_900_000_000), "0xa1", admin)
	f.add(3, []string{TopicOwnership, addrTopic(admin), addrTopic(next)}, "0x", "0xa2", next)
	f.add(4, []string{TopicRevoked, "0x" + hex.EncodeToString(id[:])}, "0x", "0xa3", admin) // old key: refused
	f.add(5, []string{TopicIssued, "0x" + hex.EncodeToString(id2[:])}, abiIssued(der2, 1_900_000_000), "0xa4", next)

	// no admin configured: the first owner comes from the constructor log
	e := NewEVM(config.EVM{RPC: srv.URL, Contract: contract, MaxRange: 10})
	evs, err := e.Poll(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	var kinds []string
	for _, ev := range evs {
		kinds = append(kinds, string(ev.Kind)+"@"+ev.Sender)
	}
	want := []string{"admin@" + admin, "issue@" + admin, "admin@" + next, "issue@" + next}
	if strings.Join(kinds, " ") != strings.Join(want, " ") {
		t.Fatalf("events %v, want %v", kinds, want)
	}
	st := e.Status()
	if st.Admin != next || st.Rejected != 1 || !strings.Contains(st.LastRejected, "not by the administrator") {
		t.Fatalf("status %+v", st)
	}
}

func TestMoveFollowsAdminCap(t *testing.T) {
	pkg, registry, admin, next, capID := "0xab", "0xfeed", "0xad", "0xbe", "0xca9"
	der := []byte("certificate")
	id := sha256.Sum256(der)
	key := "0x" + hex.EncodeToString(id[:])
	events := []map[string]any{
		// the new holder of the AdminCap issues: accepted, admin changes
		moveEventJSON(pkg, "CertIssued", next, "D1", 0, map[string]any{
			"registry": registry, "key": key, "der": "0x" + hex.EncodeToString(der), "not_after_ms": "1900000000000"}),
		// the old administrator no longer holds the AdminCap
		moveEventJSON(pkg, "CertRevoked", admin, "D2", 0, map[string]any{"registry": registry, "key": key}),
		// a third address whose transaction did not use the AdminCap
		moveEventJSON(pkg, "CertRevoked", "0xbad", "D3", 0, map[string]any{"registry": registry, "key": key}),
	}
	inputs := map[string][]string{"D1": {capID, registry}, "D2": {registry}, "D3": {registry}}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ID     any               `json:"id"`
			Method string            `json:"method"`
			Params []json.RawMessage `json:"params"`
		}
		json.NewDecoder(r.Body).Decode(&req)
		var result any
		switch req.Method {
		case "iotax_queryEvents":
			result = map[string]any{"data": events, "nextCursor": events[len(events)-1]["id"], "hasNextPage": false}
		case "iota_getTransactionBlock":
			var d string
			json.Unmarshal(req.Params[0], &d)
			var ins []map[string]string
			for _, o := range inputs[d] {
				ins = append(ins, map[string]string{"type": "object", "objectId": o})
			}
			result = map[string]any{"transaction": map[string]any{"data": map[string]any{
				"transaction": map[string]any{"kind": "ProgrammableTransaction", "inputs": ins}}}}
		default:
			t.Errorf("method %s", req.Method)
		}
		json.NewEncoder(w).Encode(map[string]any{"jsonrpc": "2.0", "id": req.ID, "result": result})
	}))
	defer srv.Close()
	m := NewMove(config.Move{RPC: srv.URL, Package: pkg, Module: "registry", Registry: registry,
		Admin: admin, AdminCap: capID, Method: "iotax_queryEvents", PageSize: 10})
	evs, err := m.Poll(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if len(evs) != 2 || evs[0].Kind != AdminChange || evs[0].Sender != next || evs[1].Kind != Issue || evs[1].Sender != next {
		t.Fatalf("events %+v", evs)
	}
	if st := m.Status(); st.Admin != next || st.Rejected != 2 {
		t.Fatalf("status %+v", st)
	}
}

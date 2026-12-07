package ledger

import (
	"context"
	"encoding/hex"
	"errors"
	"fmt"
	"math/big"
	"strconv"
	"strings"
	"time"

	"golang.org/x/crypto/sha3"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/config"
)

// Events of IOTA_src/evm/src/PkIotaRegistry.sol.
var (
	TopicIssued    = topic("CertIssued(bytes32,bytes,uint64)")
	TopicRevoked   = topic("CertRevoked(bytes32)")
	TopicOwnership = topic("OwnershipTransferred(address,address)")
)

func topic(sig string) string {
	h := sha3.NewLegacyKeccak256()
	h.Write([]byte(sig))
	return "0x" + hex.EncodeToString(h.Sum(nil))
}

// EVM reads the PkIotaRegistry logs with eth_getLogs. It follows the
// ownership of the contract: after an OwnershipTransferred log, certificate
// events are accepted only from the new owner (the contract enforces the
// same rule, so this guards against a misconfigured address).
type EVM struct {
	cfg   config.EVM
	rpc   *rpcClient
	next  uint64 // first block not read yet
	st    status
	admin string // current owner, lower case; "": not known yet

	blockTime map[uint64]time.Time
	txFrom    map[string]string
}

func NewEVM(cfg config.EVM) *EVM {
	e := &EVM{cfg: cfg, rpc: newRPC(cfg.RPC), next: cfg.StartBlock,
		blockTime: map[uint64]time.Time{}, txFrom: map[string]string{},
		admin: strings.ToLower(cfg.Admin)}
	e.st.s = Status{Backend: "evm", Endpoint: cfg.RPC, Admin: e.admin}
	return e
}

func (e *EVM) Status() Status { return e.st.get() }

func (e *EVM) contract() (string, error) {
	addr, err := config.ReadValue(e.cfg.Contract, e.cfg.ContractFile)
	if err != nil || addr == "" {
		return "", errNoTarget
	}
	addr = strings.ToLower(addr)
	if len(addr) != 42 || !strings.HasPrefix(addr, "0x") {
		return "", fmt.Errorf("bad contract address %q", addr)
	}
	return addr, nil
}

type evmLog struct {
	Address     string   `json:"address"`
	Topics      []string `json:"topics"`
	Data        string   `json:"data"`
	BlockNumber string   `json:"blockNumber"`
	TxHash      string   `json:"transactionHash"`
	LogIndex    string   `json:"logIndex"`
	Removed     bool     `json:"removed"`
}

func (e *EVM) Poll(ctx context.Context) ([]Event, error) {
	events, err := e.poll(ctx)
	e.st.polled(err, len(events))
	return events, err
}

func (e *EVM) poll(ctx context.Context) ([]Event, error) {
	contract, err := e.contract()
	if err != nil {
		return nil, err
	}
	e.st.update(func(s *Status) { s.Registry = contract })
	var head string
	if err := e.rpc.call(ctx, "eth_blockNumber", &head); err != nil {
		return nil, err
	}
	h, err := hexUint(head)
	if err != nil {
		return nil, fmt.Errorf("eth_blockNumber: %w", err)
	}
	e.st.update(func(s *Status) { s.Head = h })
	if h < e.cfg.Confirmations {
		return nil, nil
	}
	to := h - e.cfg.Confirmations
	var out []Event
	for e.next <= to {
		end := min(to, e.next+e.cfg.MaxRange-1)
		var logs []evmLog
		err := e.rpc.call(ctx, "eth_getLogs", &logs, map[string]any{
			"address":   contract,
			"fromBlock": hexOf(e.next),
			"toBlock":   hexOf(end),
			"topics":    []any{[]string{TopicIssued, TopicRevoked, TopicOwnership}},
		})
		if err != nil {
			return out, err
		}
		for _, l := range logs {
			ev, err := e.decode(ctx, contract, l)
			if err != nil {
				e.st.reject(err.Error())
				continue
			}
			out = append(out, ev)
		}
		e.next = end + 1
		e.st.update(func(s *Status) { s.Position = strconv.FormatUint(end, 10) })
	}
	return out, nil
}

func (e *EVM) decode(ctx context.Context, contract string, l evmLog) (Event, error) {
	var ev Event
	if l.Removed {
		return ev, errors.New("removed log (reorg)")
	}
	if strings.ToLower(l.Address) != contract {
		return ev, fmt.Errorf("log of %s", l.Address)
	}
	if len(l.Topics) == 0 {
		return ev, errors.New("log without topics")
	}
	if strings.ToLower(l.Topics[0]) == TopicOwnership {
		return e.ownership(ctx, l)
	}
	if len(l.Topics) != 2 {
		return ev, fmt.Errorf("log with %d topics", len(l.Topics))
	}
	id, err := hex.DecodeString(strings.TrimPrefix(l.Topics[1], "0x"))
	if err != nil || len(id) != 32 {
		return ev, fmt.Errorf("bad id topic %q", l.Topics[1])
	}
	copy(ev.ID[:], id)
	data, err := hex.DecodeString(strings.TrimPrefix(l.Data, "0x"))
	if err != nil {
		return ev, fmt.Errorf("bad log data: %w", err)
	}
	switch strings.ToLower(l.Topics[0]) {
	case TopicIssued:
		ev.Kind = Issue
		if ev.DER, ev.NotAfter, err = decodeIssued(data); err != nil {
			return ev, err
		}
	case TopicRevoked:
		ev.Kind = Revoke
	default:
		return ev, fmt.Errorf("unknown topic %s", l.Topics[0])
	}
	if err := e.locate(ctx, &ev, l); err != nil {
		return ev, err
	}
	if e.admin != "" {
		from, err := e.sender(ctx, ev.Tx)
		if err != nil {
			return ev, err
		}
		if !strings.EqualFold(from, e.admin) {
			return ev, fmt.Errorf("tx %s sent by %s, not by the administrator %s", ev.Tx, from, e.admin)
		}
		ev.Sender = from
	}
	return ev, nil
}

// locate fills the position and time of the event of log l.
func (e *EVM) locate(ctx context.Context, ev *Event, l evmLog) error {
	var err error
	if ev.Block, err = hexUint(l.BlockNumber); err != nil {
		return err
	}
	if ev.Index, err = hexUint(l.LogIndex); err != nil {
		return err
	}
	ev.Tx = l.TxHash
	ev.SeenAt = time.Now()
	ev.ChainTime = e.timeOf(ctx, ev.Block)
	return nil
}

// ownership decodes OwnershipTransferred(previousOwner, newOwner): from now
// on the new owner is the administrator.
func (e *EVM) ownership(ctx context.Context, l evmLog) (Event, error) {
	ev := Event{Kind: AdminChange}
	if len(l.Topics) != 3 {
		return ev, fmt.Errorf("OwnershipTransferred with %d topics", len(l.Topics))
	}
	t := strings.ToLower(strings.TrimPrefix(l.Topics[2], "0x"))
	if len(t) != 64 || strings.TrimLeft(t[:24], "0") != "" {
		return ev, fmt.Errorf("bad newOwner topic %q", l.Topics[2])
	}
	if err := e.locate(ctx, &ev, l); err != nil {
		return ev, err
	}
	ev.Sender = "0x" + t[24:]
	e.admin = ev.Sender
	e.st.update(func(s *Status) { s.Admin = ev.Sender })
	return ev, nil
}

// decodeIssued decodes abi.encode(bytes der, uint64 notAfter).
func decodeIssued(data []byte) ([]byte, time.Time, error) {
	if len(data) < 96 {
		return nil, time.Time{}, errors.New("short CertIssued data")
	}
	off := new(big.Int).SetBytes(data[0:32])
	notAfter := new(big.Int).SetBytes(data[32:64])
	if !off.IsUint64() || off.Uint64()+32 > uint64(len(data)) || !notAfter.IsUint64() {
		return nil, time.Time{}, errors.New("bad CertIssued encoding")
	}
	o := off.Uint64()
	n := new(big.Int).SetBytes(data[o : o+32])
	if !n.IsUint64() || o+32+n.Uint64() > uint64(len(data)) {
		return nil, time.Time{}, errors.New("bad CertIssued der length")
	}
	der := append([]byte(nil), data[o+32:o+32+n.Uint64()]...)
	return der, time.Unix(int64(notAfter.Uint64()), 0), nil
}

func (e *EVM) timeOf(ctx context.Context, block uint64) time.Time {
	if t, ok := e.blockTime[block]; ok {
		return t
	}
	var b struct {
		Timestamp string `json:"timestamp"`
	}
	if err := e.rpc.call(ctx, "eth_getBlockByNumber", &b, hexOf(block), false); err != nil {
		return time.Time{}
	}
	ts, err := hexUint(b.Timestamp)
	if err != nil {
		return time.Time{}
	}
	t := time.Unix(int64(ts), 0)
	e.blockTime[block] = t
	return t
}

func (e *EVM) sender(ctx context.Context, tx string) (string, error) {
	if f, ok := e.txFrom[tx]; ok {
		return f, nil
	}
	var t struct {
		From string `json:"from"`
	}
	if err := e.rpc.call(ctx, "eth_getTransactionByHash", &t, tx); err != nil {
		return "", err
	}
	e.txFrom[tx] = t.From
	return t.From, nil
}

func hexOf(n uint64) string { return "0x" + strconv.FormatUint(n, 16) }

func hexUint(s string) (uint64, error) {
	return strconv.ParseUint(strings.TrimPrefix(s, "0x"), 16, 64)
}

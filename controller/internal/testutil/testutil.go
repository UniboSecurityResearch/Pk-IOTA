// Package testutil has test helpers: certificates and an in-memory
// P4Runtime server that behaves like simple_switch_grpc for the requests the
// controller sends.
package testutil

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/rsa"
	"crypto/x509"
	"crypto/x509/pkix"
	"fmt"
	"math/big"
	"net"
	"sort"
	"strings"
	"sync"
	"testing"
	"time"

	p4v1 "github.com/p4lang/p4runtime/go/p4/v1"
	"google.golang.org/genproto/googleapis/rpc/code"
	rpcstatus "google.golang.org/genproto/googleapis/rpc/status"
	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

// Cert returns a self-signed certificate (DER) valid from notBefore to
// notAfter. bits 0: ECDSA P-256, else RSA of that size.
func Cert(t testing.TB, cn string, notBefore, notAfter time.Time, bits int) []byte {
	t.Helper()
	serial, _ := rand.Int(rand.Reader, new(big.Int).Lsh(big.NewInt(1), 64))
	return CertSerial(t, cn, serial, notBefore, notAfter, bits)
}

// CertSerial is Cert with a given serialNumber.
func CertSerial(t testing.TB, cn string, serial *big.Int, notBefore, notAfter time.Time, bits int) []byte {
	t.Helper()
	var key any
	var pub any
	if bits == 0 {
		k, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
		if err != nil {
			t.Fatal(err)
		}
		key, pub = k, &k.PublicKey
	} else {
		k, err := rsa.GenerateKey(rand.Reader, bits)
		if err != nil {
			t.Fatal(err)
		}
		key, pub = k, &k.PublicKey
	}
	tmpl := &x509.Certificate{
		SerialNumber: serial,
		Subject:      pkix.Name{CommonName: cn, Organization: []string{"Pk-IOTA test"}},
		NotBefore:    notBefore,
		NotAfter:     notAfter,
		URIs:         nil,
	}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, pub, key)
	if err != nil {
		t.Fatal(err)
	}
	return der
}

// FakeSwitch is an in-memory P4Runtime target.
type FakeSwitch struct {
	p4v1.UnimplementedP4RuntimeServer

	mu       sync.Mutex
	pipeline *p4v1.ForwardingPipelineConfig
	entries  map[string]*p4v1.TableEntry // non-default entries
	defaults map[uint32]*p4v1.TableEntry
	Writes   int
	// SetForwardingPipelineConfig calls (each one resets the tables).
	Pipelines int
	ops       []Op

	srv  *grpc.Server
	Addr string
}

// Op is one applied update (non-default entries).
type Op struct {
	Type    p4v1.Update_Type
	TableID uint32
}

// StartFakeSwitch listens on addr ("127.0.0.1:0" for any port).
func StartFakeSwitch(t testing.TB, addr string) *FakeSwitch {
	t.Helper()
	l, err := net.Listen("tcp", addr)
	if err != nil {
		t.Fatal(err)
	}
	f := &FakeSwitch{entries: map[string]*p4v1.TableEntry{}, defaults: map[uint32]*p4v1.TableEntry{},
		srv: grpc.NewServer(), Addr: l.Addr().String()}
	p4v1.RegisterP4RuntimeServer(f.srv, f)
	go f.srv.Serve(l)
	return f
}

// Stop simulates a switch shutting down.
func (f *FakeSwitch) Stop() { f.srv.Stop() }

func key(te *p4v1.TableEntry) string {
	ms := append([]*p4v1.FieldMatch(nil), te.GetMatch()...)
	sort.Slice(ms, func(i, j int) bool { return ms[i].GetFieldId() < ms[j].GetFieldId() })
	var b strings.Builder
	fmt.Fprintf(&b, "%d/%d", te.GetTableId(), te.GetPriority())
	for _, m := range ms {
		fmt.Fprintf(&b, "|%d:%x", m.GetFieldId(), new(big.Int).SetBytes(m.GetExact().GetValue()))
	}
	return b.String()
}

func (f *FakeSwitch) Capabilities(context.Context, *p4v1.CapabilitiesRequest) (*p4v1.CapabilitiesResponse, error) {
	return &p4v1.CapabilitiesResponse{P4RuntimeApiVersion: "1.4.0"}, nil
}

func (f *FakeSwitch) SetForwardingPipelineConfig(_ context.Context, r *p4v1.SetForwardingPipelineConfigRequest) (*p4v1.SetForwardingPipelineConfigResponse, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.pipeline = r.GetConfig()
	f.Pipelines++
	f.entries = map[string]*p4v1.TableEntry{}
	f.defaults = map[uint32]*p4v1.TableEntry{}
	return &p4v1.SetForwardingPipelineConfigResponse{}, nil
}

func (f *FakeSwitch) GetForwardingPipelineConfig(context.Context, *p4v1.GetForwardingPipelineConfigRequest) (*p4v1.GetForwardingPipelineConfigResponse, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return &p4v1.GetForwardingPipelineConfigResponse{Config: f.pipeline}, nil
}

func (f *FakeSwitch) StreamChannel(s p4v1.P4Runtime_StreamChannelServer) error {
	for {
		m, err := s.Recv()
		if err != nil {
			return err
		}
		if a := m.GetArbitration(); a != nil {
			a.Status = &rpcstatus.Status{Code: int32(code.Code_OK)}
			if err := s.Send(&p4v1.StreamMessageResponse{Update: &p4v1.StreamMessageResponse_Arbitration{Arbitration: a}}); err != nil {
				return err
			}
		}
	}
}

func (f *FakeSwitch) Write(_ context.Context, r *p4v1.WriteRequest) (*p4v1.WriteResponse, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.pipeline == nil {
		return nil, status.Error(codes.FailedPrecondition, "no pipeline")
	}
	// all or nothing, like a request with one failing update
	for _, u := range r.GetUpdates() {
		te := u.GetEntity().GetTableEntry()
		_, exists := f.entries[key(te)]
		switch {
		case u.GetType() == p4v1.Update_INSERT && exists:
			return nil, status.Error(codes.AlreadyExists, "entry exists")
		case u.GetType() == p4v1.Update_DELETE && !exists:
			return nil, status.Error(codes.NotFound, "no entry")
		case u.GetType() == p4v1.Update_MODIFY && !te.GetIsDefaultAction() && !exists:
			return nil, status.Error(codes.NotFound, "no entry")
		}
	}
	for _, u := range r.GetUpdates() {
		te := u.GetEntity().GetTableEntry()
		f.Writes++
		if !te.GetIsDefaultAction() {
			f.ops = append(f.ops, Op{u.GetType(), te.GetTableId()})
		}
		switch {
		case te.GetIsDefaultAction():
			f.defaults[te.GetTableId()] = te
		case u.GetType() == p4v1.Update_DELETE:
			delete(f.entries, key(te))
		default:
			f.entries[key(te)] = te
		}
	}
	return &p4v1.WriteResponse{}, nil
}

func (f *FakeSwitch) Read(r *p4v1.ReadRequest, s p4v1.P4Runtime_ReadServer) error {
	f.mu.Lock()
	var out []*p4v1.Entity
	for _, e := range r.GetEntities() {
		te := e.GetTableEntry()
		if te == nil {
			continue
		}
		for _, x := range f.entries {
			if x.GetTableId() == te.GetTableId() {
				out = append(out, &p4v1.Entity{Entity: &p4v1.Entity_TableEntry{TableEntry: x}})
			}
		}
	}
	f.mu.Unlock()
	return s.Send(&p4v1.ReadResponse{Entities: out})
}

// Entries returns the entries of a table id.
func (f *FakeSwitch) Entries(tableID uint32) []*p4v1.TableEntry {
	f.mu.Lock()
	defer f.mu.Unlock()
	var out []*p4v1.TableEntry
	for _, x := range f.entries {
		if x.GetTableId() == tableID {
			out = append(out, x)
		}
	}
	return out
}

// Ops returns the updates applied so far, in order.
func (f *FakeSwitch) Ops() []Op {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]Op(nil), f.ops...)
}

// Default returns the default entry written for a table id, if any.
func (f *FakeSwitch) Default(tableID uint32) *p4v1.TableEntry {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.defaults[tableID]
}

// PipelineLoads returns the number of SetForwardingPipelineConfig calls.
func (f *FakeSwitch) PipelineLoads() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.Pipelines
}

// HasPipeline reports whether a pipeline was installed.
func (f *FakeSwitch) HasPipeline() bool {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.pipeline != nil
}

// Eventually polls cond until it holds or the timeout expires.
func Eventually(t testing.TB, timeout time.Duration, what string, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		if cond() {
			return
		}
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatalf("timeout waiting for %s", what)
}

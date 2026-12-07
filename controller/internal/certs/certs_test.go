package certs

import (
	"bytes"
	"crypto/sha1"
	"crypto/x509"
	"encoding/hex"
	"encoding/pem"
	"math/big"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/testutil"
)

func TestThumbprintIsSHA1OfDER(t *testing.T) {
	now := time.Now()
	der := testutil.Cert(t, "server", now, now.Add(time.Hour), 2048)
	want := sha1.Sum(der)
	for name, in := range map[string][]byte{
		"der": der,
		"pem": pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}),
	} {
		c, err := Parse(in)
		if err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		if c.Thumbprint != want {
			t.Fatalf("%s: thumbprint %s, want SHA-1 of the DER", name, c.ThumbprintHex())
		}
		if !bytes.Equal(c.DER, der) {
			t.Fatalf("%s: DER not kept", name)
		}
		if !strings.Contains(c.Subject, "server") {
			t.Fatalf("%s: subject %q", name, c.Subject)
		}
	}
	// hashing the PEM text, as the old listeners would have done, is wrong
	p := pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der})
	if sha1.Sum(p) == want {
		t.Fatal("PEM and DER hashes should differ")
	}
}

func TestParseRejects(t *testing.T) {
	now := time.Now()
	der := testutil.Cert(t, "x", now, now.Add(time.Hour), 0)
	two := append(pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}),
		pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der})...)
	for name, in := range map[string][]byte{
		"empty":    nil,
		"garbage":  []byte("not a certificate"),
		"trailing": append(append([]byte(nil), der...), 0, 1, 2),
		"two pem":  two,
		"key pem":  pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: []byte{1}}),
	} {
		if _, err := Parse(in); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
}

var ladderFields = func() []string {
	f := []string{"meta.cert_len"}
	for i := 0; i < LadderFull; i++ {
		f = append(f, "meta.c256_"+strconv.Itoa(i))
	}
	for _, s := range []string{"128", "64", "32", "16", "8", "4", "2", "1"} {
		f = append(f, "meta.c"+s)
	}
	return f
}()

func TestLadderSplit(t *testing.T) {
	for _, n := range []int{1, 255, 256, 871, 1132, 1388, 1654, LadderMax} {
		der := make([]byte, n)
		for i := range der {
			der[i] = byte(i*7 + 1)
		}
		tokens, err := LadderTokens(der, ladderFields)
		if err != nil {
			t.Fatalf("%d: %v", n, err)
		}
		if tokens[0] != strconv.Itoa(n) {
			t.Fatalf("%d: cert_len token %s", n, tokens[0])
		}
		// concatenating the present chunks in field order gives the DER back
		var got []byte
		for i, tok := range tokens[1:] {
			if tok == "0" {
				continue
			}
			b, err := hex.DecodeString(strings.TrimPrefix(tok, "0x"))
			if err != nil {
				t.Fatal(err)
			}
			wantLen := 256
			if i >= LadderFull {
				wantLen = 128 >> (i - LadderFull)
			}
			if len(b) != wantLen {
				t.Fatalf("%d: chunk %s has %d bytes, want %d", n, ladderFields[i+1], len(b), wantLen)
			}
			got = append(got, b...)
		}
		if !bytes.Equal(got, der) {
			t.Fatalf("%d: chunks do not rebuild the DER", n)
		}
	}
	if _, err := LadderTokens(make([]byte, LadderMax+1), ladderFields); err == nil {
		t.Fatal("too large certificate accepted")
	}
	if _, err := LadderTokens([]byte{1}, []string{"meta.bogus"}); err == nil {
		t.Fatal("unknown field accepted")
	}
}

func TestBlocksAndSerial(t *testing.T) {
	now := time.Now()
	// 2^159 + 1: high bit set, so DER adds a 0x00 sign octet (21 octets)
	big21 := new(big.Int).Add(new(big.Int).Lsh(big.NewInt(1), 159), big.NewInt(1))
	for name, tc := range map[string]struct {
		serial *big.Int
		bits   int
		octets string
	}{
		"rsa2048 serial 1":       {big.NewInt(1), 2048, "01"},
		"rsa4096 serial 0x8001":  {big.NewInt(0x8001), 4096, "008001"},
		"ecdsa 21-octet serial":  {big21, 0, "00" + hex.EncodeToString(big21.Bytes())},
		"rsa1024 10-octet value": {new(big.Int).SetBytes([]byte("0123456789")), 1024, hex.EncodeToString([]byte("0123456789"))},
	} {
		der := testutil.CertSerial(t, "c", tc.serial, now, now.Add(time.Hour), tc.bits)
		n, value, blocks, err := Blocks(der)
		if err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		if value != tc.octets || n != len(tc.octets)/2 {
			t.Fatalf("%s: serial %d/%s, want %s", name, n, value, tc.octets)
		}
		if got := bytes.Join(blocks, nil); !bytes.Equal(got, der) {
			t.Fatalf("%s: blocks do not rebuild the DER", name)
		}
		for i, b := range blocks {
			if (i < len(blocks)-1 && len(b) != BlockSize) || len(b) == 0 || len(b) > BlockSize {
				t.Fatalf("%s: block %d of %d bytes", name, i, len(b))
			}
		}
		if want := (len(der) + BlockSize - 1) / BlockSize; len(blocks) != want {
			t.Fatalf("%s: %d blocks, want %d", name, len(blocks), want)
		}
	}
	der := testutil.Cert(t, "c", now, now.Add(time.Hour), 2048)
	for name, bad := range map[string][]byte{
		"empty":         nil,
		"not DER":       []byte("hello world, this is not a certificate at all"),
		"trailing data": append(append([]byte(nil), der...), 0),
		"truncated":     der[:len(der)-1],
		"0x83 length":   append([]byte{0x30, 0x83, 0x00}, der[2:]...),
	} {
		if _, _, _, err := Blocks(bad); err == nil {
			t.Fatalf("%s: accepted", name)
		}
	}
	// a v1 certificate (no version field) is not accepted
	v1 := append([]byte(nil), der...)
	i := 8 // outer and tbsCertificate headers (0x82 forms)
	if !bytes.Equal(v1[i:i+5], derVersion3) {
		t.Fatalf("unexpected test certificate layout % x", v1[:16])
	}
	v1[i] = 0x02 // the [0] tag replaced: looks like a v1 serialNumber
	if _, _, err := DERPrefix(v1); err == nil {
		t.Fatal("v1 layout accepted")
	}
}

func TestPolicy(t *testing.T) {
	now := time.Now()
	parse := func(bits int) *Cert {
		c, err := Parse(testutil.Cert(t, "p", now, now.Add(time.Hour), bits))
		if err != nil {
			t.Fatal(err)
		}
		return c
	}
	rsa1024, rsa2048, ec := parse(1024), parse(2048), parse(0)
	if rsa1024.KeyAlgorithm != "RSA" || rsa1024.KeyBits != 1024 || ec.KeyAlgorithm != "ECDSA" || ec.KeyBits != 256 {
		t.Fatalf("key info: %s/%d %s/%d", rsa1024.KeyAlgorithm, rsa1024.KeyBits, ec.KeyAlgorithm, ec.KeyBits)
	}
	p := Policy{MinRSABits: 2048, MaxRSABits: 4096, MinECBits: 256, ForbidSHA1: true}
	if err := p.Check(rsa1024); err == nil || !strings.Contains(err.Error(), "minimum 2048") {
		t.Fatalf("RSA 1024 accepted: %v", err)
	}
	for name, c := range map[string]*Cert{"rsa2048": rsa2048, "ecdsa p256": ec} {
		if err := p.Check(c); err != nil {
			t.Fatalf("%s refused: %v", name, err)
		}
	}
	if err := (Policy{MaxRSABits: 1024}).Check(rsa2048); err == nil {
		t.Fatal("RSA 2048 above the maximum accepted")
	}
	if err := (Policy{MinECBits: 384}).Check(ec); err == nil {
		t.Fatal("P-256 below the minimum accepted")
	}
	// SHA-1 signatures: refused only when forbidden; MD5 always
	sha1c := *rsa2048
	sha1c.SignatureAlgorithm = x509.SHA1WithRSA
	if err := p.Check(&sha1c); err == nil || !strings.Contains(err.Error(), "SHA-1") {
		t.Fatalf("SHA-1 signature accepted: %v", err)
	}
	if err := (Policy{}).Check(&sha1c); err != nil {
		t.Fatalf("SHA-1 refused by the empty policy: %v", err)
	}
	md5c := *rsa2048
	md5c.SignatureAlgorithm = x509.MD5WithRSA
	if err := (Policy{}).Check(&md5c); err == nil {
		t.Fatal("MD5 signature accepted")
	}
}

// Package certs turns the certificates published on the ledger into what the
// switches match: the SHA-1 thumbprint of the DER encoding (OPC UA
// ReceiverCertificateThumbprint, thumbprint_table) and, for the sender_check
// program, the DER bytes split into the fixed-width chunks of
// sender_cert_table; for sender_check_v2, the serialNumber (trusted_serial)
// and the DER in blocks (cert_block).
package certs

import (
	"bytes"
	"crypto/ecdsa"
	"crypto/ed25519"
	"crypto/rsa"
	"crypto/sha1"
	"crypto/sha256"
	"crypto/x509"
	"encoding/hex"
	"encoding/pem"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"
)

// Cert is an application instance certificate.
type Cert struct {
	DER        []byte
	Thumbprint [sha1.Size]byte   // SHA-1(DER)
	ID         [sha256.Size]byte // SHA-256(DER): the ledger key
	Subject    string
	NotBefore  time.Time
	NotAfter   time.Time
	// Public key and signature, checked against the certificate policy.
	KeyAlgorithm       string // RSA, ECDSA, Ed25519 or the x509 name
	KeyBits            int
	SignatureAlgorithm x509.SignatureAlgorithm
	// Seq: position of the issuance in the ledger (1, 2, ...), set by the
	// trusted set; the certificate id in trusted_serial and cert_block. A
	// revoked certificate keeps it, so an id is never reused.
	Seq uint32
}

// Parse accepts one DER certificate or one PEM CERTIFICATE block. The
// thumbprint is always computed over the DER bytes: hashing the PEM text
// would give a value no OPC UA stack ever sends.
func Parse(b []byte) (*Cert, error) {
	der := b
	if p, rest := pem.Decode(b); p != nil {
		if p.Type != "CERTIFICATE" {
			return nil, fmt.Errorf("PEM block %q, want CERTIFICATE", p.Type)
		}
		if len(bytes.TrimSpace(rest)) != 0 {
			return nil, errors.New("more than one PEM block")
		}
		der = p.Bytes
	}
	x, err := x509.ParseCertificate(der)
	if err != nil {
		return nil, err
	}
	if !bytes.Equal(x.Raw, der) {
		return nil, errors.New("trailing data after the certificate")
	}
	c := &Cert{
		DER:        append([]byte(nil), der...),
		Thumbprint: sha1.Sum(der),
		ID:         sha256.Sum256(der),
		Subject:    x.Subject.String(),
		NotBefore:  x.NotBefore,
		NotAfter:   x.NotAfter,

		KeyAlgorithm:       x.PublicKeyAlgorithm.String(),
		SignatureAlgorithm: x.SignatureAlgorithm,
	}
	switch k := x.PublicKey.(type) {
	case *rsa.PublicKey:
		c.KeyAlgorithm, c.KeyBits = "RSA", k.N.BitLen()
	case *ecdsa.PublicKey:
		c.KeyAlgorithm, c.KeyBits = "ECDSA", k.Curve.Params().BitSize
	case ed25519.PublicKey:
		c.KeyAlgorithm, c.KeyBits = "Ed25519", 256
	}
	return c, nil
}

// Policy: the certificates the controller lets into the trusted set. The
// zero value accepts every certificate that parses.
type Policy struct {
	MinRSABits int  // 0: no minimum
	MaxRSABits int  // 0: no maximum
	MinECBits  int  // ECDSA curve size; 0: no minimum
	ForbidSHA1 bool // SHA-1 signatures; MD2 and MD5 ones are always refused
}

// Check returns why c does not satisfy the policy, or nil.
func (p Policy) Check(c *Cert) error {
	switch c.SignatureAlgorithm {
	case x509.MD2WithRSA, x509.MD5WithRSA:
		return fmt.Errorf("%s signature", c.SignatureAlgorithm)
	case x509.SHA1WithRSA, x509.DSAWithSHA1, x509.ECDSAWithSHA1:
		if p.ForbidSHA1 {
			return fmt.Errorf("%s signature (SHA-1 is deprecated)", c.SignatureAlgorithm)
		}
	}
	switch c.KeyAlgorithm {
	case "RSA":
		if p.MinRSABits > 0 && c.KeyBits < p.MinRSABits {
			return fmt.Errorf("RSA key of %d bits, minimum %d", c.KeyBits, p.MinRSABits)
		}
		if p.MaxRSABits > 0 && c.KeyBits > p.MaxRSABits {
			return fmt.Errorf("RSA key of %d bits, maximum %d", c.KeyBits, p.MaxRSABits)
		}
	case "ECDSA":
		if p.MinECBits > 0 && c.KeyBits < p.MinECBits {
			return fmt.Errorf("ECDSA key of %d bits, minimum %d", c.KeyBits, p.MinECBits)
		}
	}
	return nil
}

func (c *Cert) ThumbprintHex() string { return hex.EncodeToString(c.Thumbprint[:]) }
func (c *Cert) IDHex() string         { return hex.EncodeToString(c.ID[:]) }

// Ladder layout of sender_cert_table (testbeds/p4src): the length, then
// LadderFull chunks of 256 bytes, then the remainder split in descending
// powers of two (128 ... 1 bytes). Absent chunks are zero.
const (
	LadderFull = 7
	LadderMax  = LadderFull*256 + 255
)

// LadderTokens returns the simple_switch_CLI match tokens of the DER for the
// match fields of sender_cert_table, given their P4Info names (any prefix:
// "meta.c256_0" or "c256_0"; "cert_len" is the length).
func LadderTokens(der []byte, fields []string) ([]string, error) {
	n := len(der)
	if n == 0 || n > LadderMax {
		return nil, fmt.Errorf("certificate of %d bytes: sender_cert_table holds 1..%d", n, LadderMax)
	}
	q, r := n/256, n%256
	chunks := map[string][]byte{}
	for i := 0; i < LadderFull; i++ {
		if i < q {
			chunks["c256_"+strconv.Itoa(i)] = der[i*256 : (i+1)*256]
		}
	}
	off := q * 256
	for size := 128; size >= 1; size /= 2 {
		if r&size != 0 {
			chunks["c"+strconv.Itoa(size)] = der[off : off+size]
			off += size
		}
	}
	tokens := make([]string, len(fields))
	for i, f := range fields {
		name := f[strings.LastIndex(f, ".")+1:]
		switch {
		case name == "cert_len":
			tokens[i] = strconv.Itoa(n)
		case strings.HasPrefix(name, "c"):
			b, ok := chunks[name]
			if !ok {
				if !validChunk(name) {
					return nil, fmt.Errorf("unknown sender_cert_table field %q", f)
				}
				tokens[i] = "0"
				continue
			}
			tokens[i] = "0x" + hex.EncodeToString(b)
		default:
			return nil, fmt.Errorf("unknown sender_cert_table field %q", f)
		}
	}
	return tokens, nil
}

func validChunk(name string) bool {
	for i := 0; i < LadderFull; i++ {
		if name == "c256_"+strconv.Itoa(i) {
			return true
		}
	}
	for size := 128; size >= 1; size /= 2 {
		if name == "c"+strconv.Itoa(size) {
			return true
		}
	}
	return false
}

// sender_check_v2 layout (testbeds/p4src, SENDER_BLOCKS).
const (
	BlockSize = 256
	MaxLeaf   = 4096 // 16 blocks
)

var derVersion3 = []byte{0xa0, 0x03, 0x02, 0x01, 0x02}

// DERPrefix reads a certificate as the sender_check_v2 parser does:
// Certificate and tbsCertificate SEQUENCE headers in the 0x81/0x82 length
// forms, version [0] {INTEGER 2}, serialNumber of 1..21 content octets. It
// returns the DER length in the outer header and the serial content octets
// (the trusted_serial key, with its length).
func DERPrefix(der []byte) (leafLen int, serial []byte, err error) {
	seq := func(i int) (next, total int, err error) {
		if len(der) < i+3 || der[i] != 0x30 {
			return 0, 0, errors.New("not a DER SEQUENCE")
		}
		switch der[i+1] {
		case 0x82:
			if len(der) < i+4 {
				return 0, 0, errors.New("truncated SEQUENCE header")
			}
			return i + 4, int(der[i+2])<<8 | int(der[i+3]) + 4, nil
		case 0x81:
			return i + 3, int(der[i+2]) + 3, nil
		}
		return 0, 0, errors.New("SEQUENCE length form not supported by sender_check_v2")
	}
	i, leafLen, err := seq(0)
	if err != nil {
		return 0, nil, err
	}
	if i, _, err = seq(i); err != nil {
		return 0, nil, err
	}
	if len(der) < i+5 || !bytes.Equal(der[i:i+5], derVersion3) {
		return 0, nil, errors.New("not an X.509 v3 certificate")
	}
	i += 5
	if len(der) < i+2 || der[i] != 0x02 || der[i+1] < 1 || der[i+1] > 21 {
		return 0, nil, errors.New("serialNumber of 1..21 octets expected")
	}
	n := int(der[i+1])
	if len(der) < i+2+n {
		return 0, nil, errors.New("truncated serialNumber")
	}
	return leafLen, der[i+2 : i+2+n], nil
}

// Blocks returns the trusted_serial key (serial length and value tokens)
// and the cert_block contents of a certificate: its DER in BlockSize-byte
// blocks, the last one shorter.
func Blocks(der []byte) (serialLen int, serialHex string, blocks [][]byte, err error) {
	leafLen, serial, err := DERPrefix(der)
	switch {
	case err != nil:
		return 0, "", nil, err
	case leafLen != len(der):
		return 0, "", nil, fmt.Errorf("DER length %d in the header, %d bytes", leafLen, len(der))
	case len(der) > MaxLeaf:
		return 0, "", nil, fmt.Errorf("certificate of %d bytes: sender_check_v2 holds at most %d", len(der), MaxLeaf)
	}
	for k := 0; k < len(der); k += BlockSize {
		blocks = append(blocks, der[k:min(k+BlockSize, len(der))])
	}
	return len(serial), hex.EncodeToString(serial), blocks, nil
}

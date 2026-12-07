// Package config reads the Pk-IOTA controller configuration (YAML). See
// controller/README.md and the lab configurations in testbeds/pkiota_e2e.
package config

import (
	"errors"
	"fmt"
	"net"
	"os"
	"strings"
	"time"

	"gopkg.in/yaml.v3"
)

type Config struct {
	Name   string `yaml:"name"`
	GUI    GUI    `yaml:"gui"`
	TLS    *TLS   `yaml:"tls"` // nil: plaintext P4Runtime
	Ledger Ledger `yaml:"ledger"`
	Policy Policy `yaml:"policy"`
	// Certificates accepted from the ledger; see CertPolicy.
	CertPolicy CertPolicy `yaml:"cert_policy"`
	Switches   []Switch   `yaml:"switches"`
	// Full reconciliation of every switch, besides the one after each
	// ledger change and at each certificate expiry.
	Resync time.Duration `yaml:"resync"`
	// JSON lines with every ledger event and table change (propagation
	// measurements). Empty: none.
	EventsLog string `yaml:"events_log"`
}

type GUI struct {
	// host:port of the web GUI and JSON API (default 0.0.0.0:3333); "off"
	// disables it.
	Listen string `yaml:"listen"`
	// HTTP basic authentication; no user: no authentication.
	User         string `yaml:"user"`
	Password     string `yaml:"password"`
	PasswordFile string `yaml:"password_file"`
	// Topology shown by /topology (format of the P4AAS GUI: hosts,
	// switches, links). Optional.
	Topology string `yaml:"topology"`
	// Read-only GUI: no rule changes.
	ReadOnly bool `yaml:"read_only"`
}

// TLS of the P4Runtime connections: PEM files, as created by
// controller/pki.sh. The controller presents Cert to the switches and checks
// theirs against CA.
type TLS struct {
	CA   string `yaml:"ca"`
	Cert string `yaml:"cert"`
	Key  string `yaml:"key"`
}

type Ledger struct {
	Backend string        `yaml:"backend"` // evm | move | file
	Poll    time.Duration `yaml:"poll"`
	EVM     EVM           `yaml:"evm"`
	Move    Move          `yaml:"move"`
	File    File          `yaml:"file"`
}

// EVM: the PkIotaRegistry contract (IOTA_src/evm) on an EVM chain (IOTA EVM,
// or anvil in the labs).
type EVM struct {
	RPC           string `yaml:"rpc"`
	Contract      string `yaml:"contract"`
	ContractFile  string `yaml:"contract_file"` // file holding the address (written at deployment)
	StartBlock    uint64 `yaml:"start_block"`
	Confirmations uint64 `yaml:"confirmations"`
	MaxRange      uint64 `yaml:"max_range"` // blocks per eth_getLogs
	// Optional: only accept transactions sent by this address (the
	// contract already restricts writes to its owner).
	Admin string `yaml:"admin"`
}

// Move: the pkiota::registry package (IOTA_src/move/pkiota) on IOTA (L1).
type Move struct {
	RPC          string `yaml:"rpc"`
	Package      string `yaml:"package"`
	PackageFile  string `yaml:"package_file"`
	Module       string `yaml:"module"`
	Registry     string `yaml:"registry"` // shared Registry object id; optional filter
	RegistryFile string `yaml:"registry_file"`
	Admin        string `yaml:"admin"` // optional: accepted event sender
	// The AdminCap object (id, or a file holding it). With admin set, an
	// event sent by another address is accepted if its transaction used
	// this AdminCap: the capability was transferred, and that address is
	// the administrator from then on.
	AdminCap     string `yaml:"admin_cap"`
	AdminCapFile string `yaml:"admin_cap_file"`
	Method       string `yaml:"method"`
	PageSize     int    `yaml:"page_size"`
}

// File: JSON lines {"op":"issue","der":"<base64>","not_after":<unix>} /
// {"op":"revoke","id":"0x<sha256>"}; for tests and labs without a chain.
type File struct {
	Path string `yaml:"path"`
}

// Policy: default actions of pkiota_policy and pkiota_flow_policy, when the
// program has them (testbeds/p4src).
type Policy struct {
	AllowNone bool `yaml:"allow_none"`
	AllowSign bool `yaml:"allow_sign"`
	// Forward the payload of TCP flows whose SYN the switch did not see
	// (pcap replays, flows older than the switch). Default: dropped.
	AllowUntracked bool `yaml:"allow_untracked"`
	// Flow slots one source address may hold (pkiota_flow_limits); 0: the
	// default of the program (1024).
	SrcQuota int `yaml:"src_quota"`
	// Legacy devices that cannot use Sign&Encrypt: an OPN from or to one
	// of these addresses may also use the policies allowed here
	// (legacy_src / legacy_dst).
	Legacy []LegacyEndpoint `yaml:"legacy_endpoints"`
}

// LegacyEndpoint: an IPv4 address and the extra policies it may use.
type LegacyEndpoint struct {
	Address   string `yaml:"address"`
	AllowNone bool   `yaml:"allow_none"`
	AllowSign bool   `yaml:"allow_sign"`
}

// CertPolicy: a certificate issued on the ledger that does not satisfy it is
// listed as rejected and never installed. The defaults are the requirements
// of the OPC UA RSA security policies that are not deprecated
// (Basic256Sha256, Aes128_Sha256_RsaOaep, Aes256_Sha256_RsaPss): RSA keys of
// 2048 to 4096 bits, no SHA-1 signatures; ECDSA keys of at least 256 bits.
type CertPolicy struct {
	MinRSABits int  `yaml:"min_rsa_bits"` // default 2048
	MaxRSABits int  `yaml:"max_rsa_bits"` // default 4096
	MinECBits  int  `yaml:"min_ec_bits"`  // default 256
	AllowSHA1  bool `yaml:"allow_sha1"`   // accept SHA-1 signatures (legacy devices)
	// Accept every certificate that parses (no checks).
	Disabled bool `yaml:"disabled"`
}

type Switch struct {
	Name       string `yaml:"name"`
	Address    string `yaml:"address"` // host:port of simple_switch_grpc
	DeviceID   uint64 `yaml:"device_id"`
	ServerName string `yaml:"server_name"` // name in its TLS certificate; default Name
	// push: the controller installs JSON+P4Info (simple_switch_grpc
	// --no-p4); attach: it reads the P4Info of the program already loaded.
	Pipeline string `yaml:"pipeline"`
	JSON     string `yaml:"json"`
	P4Info   string `yaml:"p4info"`
	// simple_switch_CLI file with the static entries (dmac_forward ...).
	Commands string `yaml:"commands"`
}

const (
	Push   = "push"
	Attach = "attach"
)

func Load(path string) (*Config, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return Parse(b)
}

func Parse(b []byte) (*Config, error) {
	c := &Config{}
	dec := yaml.NewDecoder(strings.NewReader(string(b)))
	dec.KnownFields(true)
	if err := dec.Decode(c); err != nil {
		return nil, err
	}
	return c, c.setDefaults()
}

func (c *Config) setDefaults() error {
	if c.Name == "" {
		c.Name = "pkiota-controller"
	}
	if c.GUI.Listen == "" {
		c.GUI.Listen = "0.0.0.0:3333"
	}
	if c.GUI.PasswordFile != "" && c.GUI.Password == "" {
		b, err := os.ReadFile(c.GUI.PasswordFile)
		if err != nil {
			return fmt.Errorf("gui.password_file: %w", err)
		}
		c.GUI.Password = strings.TrimSpace(string(b))
	}
	if c.GUI.User != "" && c.GUI.Password == "" {
		return errors.New("gui: user without password")
	}
	if c.Resync == 0 {
		c.Resync = 30 * time.Second
	}
	if q := c.Policy.SrcQuota; q < 0 || q > 0xFFFF {
		return fmt.Errorf("policy.src_quota: %d (0..65535)", q)
	}
	for i, l := range c.Policy.Legacy {
		ip := net.ParseIP(l.Address)
		if ip == nil || ip.To4() == nil {
			return fmt.Errorf("policy.legacy_endpoints[%d]: %q is not an IPv4 address", i, l.Address)
		}
	}
	if cp := &c.CertPolicy; !cp.Disabled {
		if cp.MinRSABits == 0 {
			cp.MinRSABits = 2048
		}
		if cp.MaxRSABits == 0 {
			cp.MaxRSABits = 4096
		}
		if cp.MinECBits == 0 {
			cp.MinECBits = 256
		}
		if cp.MaxRSABits < cp.MinRSABits {
			return errors.New("cert_policy: max_rsa_bits below min_rsa_bits")
		}
	}
	if c.Ledger.Poll == 0 {
		c.Ledger.Poll = time.Second
	}
	switch c.Ledger.Backend {
	case "evm":
		e := &c.Ledger.EVM
		if e.RPC == "" {
			return errors.New("ledger.evm.rpc is required")
		}
		if e.Contract == "" && e.ContractFile == "" {
			return errors.New("ledger.evm: contract or contract_file is required")
		}
		if e.MaxRange == 0 {
			e.MaxRange = 2000
		}
	case "move":
		m := &c.Ledger.Move
		if m.RPC == "" {
			return errors.New("ledger.move.rpc is required")
		}
		if m.Package == "" && m.PackageFile == "" {
			return errors.New("ledger.move: package or package_file is required")
		}
		if m.Module == "" {
			m.Module = "registry"
		}
		if m.Method == "" {
			m.Method = "iotax_queryEvents"
		}
		if m.PageSize == 0 {
			m.PageSize = 50
		}
	case "file":
		if c.Ledger.File.Path == "" {
			return errors.New("ledger.file.path is required")
		}
	default:
		return fmt.Errorf("ledger.backend: %q (evm, move or file)", c.Ledger.Backend)
	}
	if len(c.Switches) == 0 {
		return errors.New("no switches")
	}
	names := map[string]bool{}
	for i := range c.Switches {
		s := &c.Switches[i]
		if s.Name == "" || s.Address == "" {
			return fmt.Errorf("switch %d: name and address are required", i)
		}
		if names[s.Name] {
			return fmt.Errorf("switch %s: duplicate name", s.Name)
		}
		names[s.Name] = true
		if s.DeviceID == 0 {
			s.DeviceID = uint64(i + 1)
		}
		if s.ServerName == "" {
			s.ServerName = s.Name
		}
		switch s.Pipeline {
		case "":
			s.Pipeline = Push
			fallthrough
		case Push:
			if s.JSON == "" || s.P4Info == "" {
				return fmt.Errorf("switch %s: pipeline push needs json and p4info", s.Name)
			}
		case Attach:
		default:
			return fmt.Errorf("switch %s: pipeline %q (push or attach)", s.Name, s.Pipeline)
		}
	}
	return nil
}

// ReadValue returns value, or the trimmed content of file when value is
// empty (addresses written by the deployment scripts).
func ReadValue(value, file string) (string, error) {
	if value != "" || file == "" {
		return value, nil
	}
	b, err := os.ReadFile(file)
	if err != nil {
		return "", err
	}
	return strings.TrimSpace(string(b)), nil
}

package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestDefaults(t *testing.T) {
	c, err := Parse([]byte(`
ledger:
  backend: evm
  evm: {rpc: "http://100.0.1.20:8545", contract_file: /shared/pkiota/contract}
switches:
  - {name: s1, address: "100.0.1.1:50051", json: s1.json, p4info: s1.p4info.txtpb}
  - {name: s2, address: "100.0.1.2:50051", pipeline: attach}
`))
	if err != nil {
		t.Fatal(err)
	}
	if c.GUI.Listen != "0.0.0.0:3333" || c.Resync != 30*time.Second || c.Ledger.Poll != time.Second ||
		c.Ledger.EVM.MaxRange != 2000 {
		t.Fatalf("defaults: %+v", c)
	}
	if s := c.Switches[1]; s.DeviceID != 2 || s.ServerName != "s2" || s.Pipeline != Attach {
		t.Fatalf("switch defaults: %+v", s)
	}
	if c.Switches[0].Pipeline != Push {
		t.Fatal("default pipeline is push")
	}
}

func TestErrors(t *testing.T) {
	base := "switches:\n  - {name: s1, address: a, json: j, p4info: p}\n"
	for name, text := range map[string]string{
		"no backend":     base,
		"bad backend":    "ledger: {backend: tangle}\n" + base,
		"evm no rpc":     "ledger: {backend: evm, evm: {contract: '0x1'}}\n" + base,
		"move no pkg":    "ledger: {backend: move, move: {rpc: x}}\n" + base,
		"no switches":    "ledger: {backend: file, file: {path: x}}\n",
		"push no files":  "ledger: {backend: file, file: {path: x}}\nswitches:\n  - {name: s1, address: a}\n",
		"duplicate":      "ledger: {backend: file, file: {path: x}}\n" + base + "  - {name: s1, address: b, json: j, p4info: p}\n",
		"unknown field":  "ledger: {backend: file, file: {path: x}, typo: 1}\n" + base,
		"user no passwd": "gui: {user: admin}\nledger: {backend: file, file: {path: x}}\n" + base,
	} {
		if _, err := Parse([]byte(text)); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
}

func TestPasswordFileAndReadValue(t *testing.T) {
	dir := t.TempDir()
	pw := filepath.Join(dir, "pw")
	os.WriteFile(pw, []byte("  secret\n"), 0o600)
	c, err := Parse([]byte("gui: {user: admin, password_file: " + pw + "}\nledger: {backend: file, file: {path: x}}\n" +
		"switches:\n  - {name: s1, address: a, json: j, p4info: p}\n"))
	if err != nil || c.GUI.Password != "secret" {
		t.Fatalf("%v %q", err, c.GUI.Password)
	}
	addr := filepath.Join(dir, "addr")
	os.WriteFile(addr, []byte("0xABC\n"), 0o644)
	if v, err := ReadValue("", addr); err != nil || v != "0xABC" {
		t.Fatalf("%q %v", v, err)
	}
	if v, _ := ReadValue("0x1", addr); v != "0x1" {
		t.Fatal("explicit value must win")
	}
	if _, err := ReadValue("", filepath.Join(dir, "missing")); err == nil || !strings.Contains(err.Error(), "no such file") {
		t.Fatal(err)
	}
}

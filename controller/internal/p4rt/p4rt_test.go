package p4rt

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/certs"
)

func loadInfo(t *testing.T) *Info {
	t.Helper()
	text, err := os.ReadFile("../testdata/pkiota.p4info.txtpb")
	if err != nil {
		t.Fatal(err)
	}
	info, err := ParseInfo(text)
	if err != nil {
		t.Fatal(err)
	}
	return info
}

func TestThumbprintEntryRoundTrip(t *testing.T) {
	info := loadInfo(t)
	th := "0x00c51b3f5a2b1d0e9f8a7b6c5d4e3f2a1b0c9d8e" // leading zero byte: canonical encoding drops it
	e, err := info.Build("thumbprint_table", "NoAction", []string{th}, nil, 0)
	if err != nil {
		t.Fatal(err)
	}
	te := e.TableEntry()
	if v := te.GetMatch()[0].GetExact().GetValue(); len(v) != 19 {
		t.Fatalf("canonical value of %d bytes", len(v))
	}
	d := info.Describe(te)
	if d.Table != "thumbprint_table" || d.Action != "NoAction" || d.Match[0] != "0xc51b3f5a2b1d0e9f8a7b6c5d4e3f2a1b0c9d8e" {
		t.Fatalf("%+v", d)
	}
	if _, err := info.Build("thumbprint_table", "NoAction", []string{"0x1" + strings.Repeat("0", 40)}, nil, 0); err == nil {
		t.Fatal("161-bit thumbprint accepted")
	}
}

// The commands.txt of the labs must translate (dmac_forward and the static
// thumbprint lines of the overhead runners).
func TestLabCommands(t *testing.T) {
	info := loadInfo(t)
	files, _ := filepath.Glob("../../../testbeds/*/s1/commands.txt")
	more, _ := filepath.Glob("../../../testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4/s_*/commands.txt")
	files = append(files, more...)
	if len(files) == 0 {
		t.Skip("testbeds not found")
	}
	for _, f := range files {
		text, err := os.ReadFile(f)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := info.ParseCommands(text); err != nil {
			t.Errorf("%s: %v", f, err)
		}
	}
}

func TestPolicyDefault(t *testing.T) {
	info := loadInfo(t)
	e, err := info.BuildDefault("pkiota_policy", "set_policy", []string{"1", "0"})
	if err != nil {
		t.Fatal(err)
	}
	te := e.TableEntry()
	if !te.GetIsDefaultAction() || len(te.GetAction().GetAction().GetParams()) != 2 {
		t.Fatalf("%v", te)
	}
	if _, err := info.BuildDefault("pkiota_policy", "set_policy", []string{"2", "0"}); err == nil {
		t.Fatal("2 fits in 1 bit?")
	}
}

// The P4Info of the real programs (testbeds/p4src, compiled with
// p4c-bm2-ss): every entry the controller writes must build.
func TestRealPrograms(t *testing.T) {
	for _, f := range []string{"extraction_v2", "sender_check"} {
		text, err := os.ReadFile("../testdata/" + f + ".p4info.txtpb")
		if err != nil {
			t.Fatal(err)
		}
		info, err := ParseInfo(text)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := info.Build("thumbprint_table", "NoAction", []string{"0x" + strings.Repeat("ab", 20)}, nil, 0); err != nil {
			t.Errorf("%s: thumbprint: %v", f, err)
		}
		if _, err := info.BuildDefault("pkiota_policy", "set_policy", []string{"1", "0"}); err != nil {
			t.Errorf("%s: policy: %v", f, err)
		}
		if _, err := info.BuildDefault("pkiota_flow_policy", "set_flow_policy", []string{"0"}); err != nil {
			t.Errorf("%s: flow policy: %v", f, err)
		}
		if _, err := info.Counter("pkiota_events"); err != nil {
			t.Errorf("%s: %v", f, err)
		}
		st, err := info.Table("sender_cert_table")
		if f == "extraction_v2" {
			if err == nil {
				t.Errorf("extraction_v2 has sender_cert_table")
			}
			continue
		}
		if err != nil {
			t.Fatal(err)
		}
		var fields []string
		for _, mf := range st.GetMatchFields() {
			fields = append(fields, mf.GetName())
		}
		for _, n := range []int{871, 1132, 1388, 1654, certs.LadderMax} {
			der := make([]byte, n)
			for i := range der {
				der[i] = byte(i)
			}
			tokens, err := certs.LadderTokens(der, fields)
			if err != nil {
				t.Fatalf("%d: %v", n, err)
			}
			if _, err := info.Build("sender_cert_table", "NoAction", tokens, nil, 0); err != nil {
				t.Errorf("%d bytes: %v", n, err)
			}
		}
	}
}

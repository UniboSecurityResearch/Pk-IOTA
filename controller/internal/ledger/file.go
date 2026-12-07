package ledger

import (
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/config"
)

// File reads events from a JSON lines file, one per line:
//
//	{"op":"issue","der":"<base64 DER>","not_after":<unix seconds>}
//	{"op":"revoke","id":"<hex SHA-256 of the DER>"}
//
// Lines appended later are read by the next Poll. It stands in for a chain
// in unit tests and in labs that only need a static trusted set.
type File struct {
	cfg  config.File
	line int // lines already read
	st   status
}

func NewFile(cfg config.File) *File {
	f := &File{cfg: cfg}
	f.st.s = Status{Backend: "file", Endpoint: cfg.Path, Registry: cfg.Path}
	return f
}

func (f *File) Status() Status { return f.st.get() }

func (f *File) Poll(ctx context.Context) ([]Event, error) {
	events, err := f.poll()
	f.st.polled(err, len(events))
	return events, err
}

func (f *File) poll() ([]Event, error) {
	b, err := os.ReadFile(f.cfg.Path)
	if errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	var out []Event
	// Only complete lines: a writer may be appending the last one.
	lines := strings.Split(string(b), "\n")
	for n := f.line; n < len(lines)-1; n++ {
		f.line = n + 1
		line := strings.TrimSpace(lines[n])
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		ev, err := parseFileEvent(line)
		if err != nil {
			f.st.reject(fmt.Sprintf("line %d: %v", n+1, err))
			continue
		}
		ev.Block, ev.SeenAt = uint64(n+1), time.Now()
		out = append(out, ev)
	}
	f.st.update(func(s *Status) { s.Position = "line " + strconv.Itoa(f.line); s.Head = uint64(f.line) })
	return out, nil
}

func parseFileEvent(line string) (Event, error) {
	var r struct {
		Op       string `json:"op"`
		DER      string `json:"der"`
		NotAfter int64  `json:"not_after"`
		ID       string `json:"id"`
	}
	var ev Event
	if err := json.Unmarshal([]byte(line), &r); err != nil {
		return ev, err
	}
	switch r.Op {
	case "issue":
		der, err := base64.StdEncoding.DecodeString(r.DER)
		if err != nil {
			return ev, fmt.Errorf("der: %w", err)
		}
		ev.Kind, ev.DER, ev.ID = Issue, der, sha256.Sum256(der)
		ev.NotAfter = time.Unix(r.NotAfter, 0)
	case "revoke":
		id, err := hex.DecodeString(strings.TrimPrefix(r.ID, "0x"))
		if err != nil || len(id) != 32 {
			return ev, fmt.Errorf("bad id %q", r.ID)
		}
		ev.Kind = Revoke
		copy(ev.ID[:], id)
	default:
		return ev, fmt.Errorf("op %q (issue or revoke)", r.Op)
	}
	return ev, nil
}

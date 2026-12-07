#!/usr/bin/env python3
"""Helpers of run_motra_controller.sh (M1, MOTRA with the Pk-IOTA controller).

  motra_controller_tool.py wait-table EVENTS THUMB OP T0 SW[,SW...]
      exit 0 when every switch has a thumbprint_table OP (insert|delete) of
      THUMB written at or after T0 (unix seconds) in the controller events
  motra_controller_tool.py switch-ready NAME T0 < /api/switches JSON
      exit 0 when the switch is ready and was configured at or after T0
  motra_controller_tool.py count SHARED PREFIX SW[,SW...]
      OpenSecureChannel messages with a certificate in the captures
      SHARED/PREFIX_<switch>_eth<p>_<in|out>.pcap: requests entering each
      switch (to port 4840) and leaving it (forwarded), responses leaving it
      (from port 4840), and the ERR messages of the servers
  motra_controller_tool.py propagation OUT SW[,SW...]
      OUT/propagation.csv and OUT/propagation_summary.md from
      OUT/admin_actions.jsonl and OUT/ctl_events.jsonl (raw timestamps, all
      taken on the same host; no sample is altered or discarded)
"""
import csv
import json
import re
import statistics
import sys
from collections import Counter
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from common_pcap_analysis import iter_port_packets, parse_opn  # noqa: E402

PORT = 4840


def ts(v):
    """Unix seconds of a JSON number or an RFC 3339 string (any precision)."""
    if v is None or v == "":
        return None
    if isinstance(v, (int, float)):
        return float(v)
    m = re.match(r"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(\.\d+)?(Z|[+-]\d\d:\d\d)?$", str(v))
    if not m:
        return None
    zone = (m.group(3) or "+00:00").replace("Z", "+00:00")
    return datetime.fromisoformat(m.group(1) + zone).timestamp() + (float(m.group(2)) if m.group(2) else 0.0)


def jsonl(path):
    p = Path(path)
    if not p.exists():
        return []
    out = []
    for line in p.read_text().splitlines():
        line = line.strip()
        if line.startswith("{"):
            try:
                out.append(json.loads(line))
            except json.JSONDecodeError:
                pass
    return out


def table_events(events, op):
    """(switch, thumbprint) -> sorted times of thumbprint_table OP."""
    out = {}
    for e in events:
        if e.get("type") == "table" and e.get("table") == "thumbprint_table" and e.get("op") == op \
                and e.get("thumbprint"):
            t = ts(e.get("ts"))
            if t is not None:
                out.setdefault((e.get("switch"), e["thumbprint"]), []).append(t)
    return {k: sorted(v) for k, v in out.items()}


def first_after(times, t0):
    for t in times or ():
        if t >= t0:
            return t
    return None


def wait_table(events_path, thumb, op, t0, switches):
    ev = table_events(jsonl(events_path), op)
    thumb = thumb.lower().removeprefix("0x")
    return 0 if all(first_after(ev.get((sw, thumb)), float(t0)) is not None for sw in switches) else 1


def switch_ready(name, t0):
    try:
        d = json.load(sys.stdin)
    except json.JSONDecodeError:
        return 1
    for sw in d or []:
        t = ts(sw.get("configured_at"))
        if sw.get("name") == name and sw.get("ready") and t is not None and t >= float(t0):
            return 0
    return 1


def count(shared, prefix, switches):
    out = {}
    for sw in switches:
        ins = sorted(Path(shared).glob(f"{prefix}_{sw}_eth*_in.pcap"))
        outs = sorted(Path(shared).glob(f"{prefix}_{sw}_eth*_out.pcap"))
        opn = lambda p: (o := parse_opn(p.payload)) is not None and o.has_sender_certificate  # noqa: E731
        req_in = sum(1 for p in iter_port_packets(ins, PORT) if p.dst_port == PORT and opn(p))
        req_out, resp_out, err_out = 0, Counter(), 0
        for p in iter_port_packets(outs, PORT):
            if p.dst_port == PORT and opn(p):
                req_out += 1
            elif p.src_port == PORT and opn(p):
                resp_out[p.src_ip] += 1
            elif p.src_port == PORT and p.payload.startswith(b"ERR"):
                err_out += 1
        out[sw] = {"requests_in": req_in, "requests_out": req_out, "responses_out": sum(resp_out.values()),
                   "responses_by_server": resp_out, "server_errors_out": err_out}
    print(json.dumps(out, sort_keys=True))
    return 0


def stats(values):
    v = sorted(x for x in values if x is not None)
    if not v:
        return {"n": 0}
    return {"n": len(v), "mean": statistics.fmean(v), "std": statistics.stdev(v) if len(v) > 1 else 0.0,
            "min": v[0], "median": statistics.median(v), "p95": v[int(0.95 * (len(v) - 1))], "max": v[-1]}


def propagation(out_dir, switches):
    out = Path(out_dir)
    events = jsonl(out / "ctl_events.jsonl")
    seen = {}
    for e in events:
        if e.get("type") == "ledger" and e.get("thumbprint"):
            seen.setdefault((e.get("kind"), e["thumbprint"]), []).append(ts(e.get("seen_at")))
    tables = {"issue": table_events(events, "insert"), "revoke": table_events(events, "delete")}
    rows = []
    for act in jsonl(out / "admin_actions.jsonl"):
        if act.get("action") not in ("issue", "revoke"):
            continue
        th = (act.get("thumbprint") or "").lower().removeprefix("0x")
        t0 = ts(act.get("t_submit"))
        if t0 is None:
            continue
        t_seen = first_after(sorted(t for t in seen.get((act["action"], th), []) if t is not None), t0)
        for sw in switches:
            t_inst = first_after(tables[act["action"]].get((sw, th)), t0) if act.get("ok") else None
            rows.append({"label": act.get("label", ""), "action": act["action"], "ok": act.get("ok"), "switch": sw,
                         "thumbprint": th, "t_submit": t0, "t_confirmed": ts(act.get("t_confirmed")),
                         "t_seen": t_seen, "t_installed": t_inst,
                         "confirm_s": None if ts(act.get("t_confirmed")) is None else ts(act.get("t_confirmed")) - t0,
                         "seen_s": None if t_seen is None else t_seen - t0,
                         "installed_s": None if t_inst is None else t_inst - t0})
    fields = ["label", "action", "ok", "switch", "thumbprint", "t_submit", "t_confirmed", "t_seen", "t_installed",
              "confirm_s", "seen_s", "installed_s"]
    with open(out / "propagation.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(rows)
    fmt = lambda v: "" if v is None else f"{v:.3f}"  # noqa: E731
    md = ["| action | switch | metric | n | mean (s) | std | min | median | p95 | max |", "|---|---|---|---|---|---|---|---|---|---|"]
    for action in ("issue", "revoke"):
        sel = [r for r in rows if r["action"] == action]
        for sw in switches:
            st = stats(r["installed_s"] for r in sel if r["switch"] == sw)
            md.append(f"| {action} | {sw} | installed_s | {st['n']} | {fmt(st.get('mean'))} | {fmt(st.get('std'))} | "
                      f"{fmt(st.get('min'))} | {fmt(st.get('median'))} | {fmt(st.get('p95'))} | {fmt(st.get('max'))} |")
        # spread: last switch written - first switch written, per ledger action
        spread = []
        for key in sorted({(r["label"], r["t_submit"]) for r in sel}):
            v = [r["installed_s"] for r in sel if (r["label"], r["t_submit"]) == key and r["installed_s"] is not None]
            if len(v) == len(switches):
                spread.append(max(v) - min(v))
        st = stats(spread)
        md.append(f"| {action} | all | spread_s | {st['n']} | {fmt(st.get('mean'))} | {fmt(st.get('std'))} | "
                  f"{fmt(st.get('min'))} | {fmt(st.get('median'))} | {fmt(st.get('p95'))} | {fmt(st.get('max'))} |")
    (out / "propagation_summary.md").write_text("\n".join(md) + "\n")
    print("\n".join(md))
    return 0


def main(argv):
    if len(argv) == 7 and argv[1] == "wait-table":
        return wait_table(argv[2], argv[3], argv[4], argv[5], argv[6].split(","))
    if len(argv) == 4 and argv[1] == "switch-ready":
        return switch_ready(argv[2], argv[3])
    if len(argv) == 5 and argv[1] == "count":
        return count(argv[2], argv[3], argv[4].split(","))
    if len(argv) == 4 and argv[1] == "propagation":
        return propagation(argv[2], argv[3].split(","))
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))

#!/usr/bin/env python3
"""Summarise run_pkiota_e2e.sh campaigns.

  analyze_pkiota_e2e.py CAMPAIGN_DIR [--out DIR]

CAMPAIGN_DIR holds one directory per run (<ledger>_<variant>/) with
results.jsonl, admin_actions.jsonl and ctl_events.jsonl. Writes:
  scenarios.csv / scenarios.md   outcome of every scenario in every run
  propagation.csv                one row per issue/revoke, raw timestamps
  propagation_summary.csv / .md  statistics per ledger, P4 variant and action

Propagation uses only raw timestamps, all taken on the same host (the lab
containers share the host clock):
  confirm    t_confirmed - t_submit   (admin tool: receipt / effects)
  seen       ledger event seen_at - t_submit   (controller read it)
  installed  thumbprint_table insert/delete ts - t_submit   (switch updated;
             sender_check_v2 writes its blocks and serial entry before the
             thumbprint and removes the serial entry first, so for it the
             revoke time is an upper bound)
No sample is altered or discarded; missing values are left empty.
"""
import argparse
import csv
import json
import math
import re
import statistics
from datetime import datetime
from pathlib import Path


def ts(v):
    if v is None or v == "":
        return None
    if isinstance(v, (int, float)):
        return float(v)
    # Go writes RFC 3339 with nanoseconds; Python < 3.11 parses at most
    # microseconds: keep 6 fractional digits (sub-microsecond is noise here).
    v = re.sub(r"\.(\d+)", lambda m: "." + (m.group(1) + "000000")[:6], v.replace("Z", "+00:00"), count=1)
    return datetime.fromisoformat(v).timestamp()


def jsonl(path):
    out = []
    if path.exists():
        for line in path.read_text().splitlines():
            line = line.strip()
            if line.startswith("{"):
                try:
                    out.append(json.loads(line))
                except json.JSONDecodeError:
                    pass
    return out


def stats(xs):
    xs = [x for x in xs if x is not None]
    if not xs:
        return {}
    s = sorted(xs)
    p = lambda q: s[min(len(s) - 1, max(0, math.ceil(q * len(s)) - 1))]
    return {"n": len(xs), "mean": statistics.fmean(xs), "std": statistics.stdev(xs) if len(xs) > 1 else 0.0,
            "min": s[0], "median": statistics.median(s), "p95": p(0.95), "max": s[-1]}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("campaign")
    ap.add_argument("--out")
    a = ap.parse_args()
    camp = Path(a.campaign)
    out = Path(a.out) if a.out else camp
    out.mkdir(parents=True, exist_ok=True)
    runs = sorted(d for d in camp.iterdir() if (d / "results.jsonl").exists())

    rows, prop = [], []
    for d in runs:
        for r in jsonl(d / "results.jsonl"):
            rows.append({"run": d.name, "ledger": r["ledger"], "variant": r["variant"], "scenario": r["scenario"],
                         "description": r["description"], "expected": r["expected"],
                         "observed": r["observed"], "pass": r["pass"]})
        events = jsonl(d / "ctl_events.jsonl")
        seen, table = {}, {}
        for e in events:
            if e.get("type") == "ledger" and e.get("thumbprint"):
                seen.setdefault((e["kind"], e["thumbprint"]), ts(e.get("seen_at")))
            if e.get("type") == "table" and e.get("table") == "thumbprint_table" and e.get("thumbprint"):
                kind = "issue" if e.get("op") == "insert" else "revoke"
                table.setdefault((kind, e["thumbprint"]), ts(e.get("ts")))
        for act in jsonl(d / "admin_actions.jsonl"):
            if act.get("action") not in ("issue", "revoke"):
                continue
            th = (act.get("thumbprint") or "").removeprefix("0x")
            t0 = ts(act.get("t_submit"))
            row = {"run": d.name, "label": act.get("label", ""), "action": act["action"], "ok": act.get("ok"),
                   "thumbprint": th, "t_submit": t0, "t_confirmed": ts(act.get("t_confirmed")),
                   "t_seen": seen.get((act["action"], th)), "t_installed": table.get((act["action"], th))}
            for k, src in (("confirm_s", "t_confirmed"), ("seen_s", "t_seen"), ("installed_s", "t_installed")):
                row[k] = (row[src] - t0) if (row[src] is not None and t0 is not None and act.get("ok")) else None
            prop.append(row)

    with open(out / "scenarios.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()) if rows else ["run"])
        w.writeheader()
        w.writerows(rows)
    # scenario x run matrix
    runs_order = [d.name for d in runs]
    scen = []
    for r in rows:
        if r["scenario"] not in scen:
            scen.append(r["scenario"])
    by = {(r["scenario"], r["run"]): r for r in rows}
    desc = {r["scenario"]: r["description"] for r in rows}
    lines = ["| scenario | description | " + " | ".join(runs_order) + " |",
             "|---|---|" + "---|" * len(runs_order)]
    for s in scen:
        cells = []
        for run in runs_order:
            r = by.get((s, run))
            cells.append("" if r is None else f"{r['observed']} {'✓' if r['pass'] else '✗ (exp. ' + r['expected'] + ')'}")
        lines.append(f"| {s} | {desc[s]} | " + " | ".join(cells) + " |")
    total, passed = len(rows), sum(1 for r in rows if r["pass"])
    lines += ["", f"{passed}/{total} scenario outcomes as expected."]
    (out / "scenarios.md").write_text("\n".join(lines) + "\n")

    with open(out / "propagation.csv", "w", newline="") as f:
        fields = ["run", "label", "action", "ok", "thumbprint", "t_submit", "t_confirmed", "t_seen", "t_installed",
                  "confirm_s", "seen_s", "installed_s"]
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(prop)
    summ = []
    # run directories are <ledger>_<variant> (ledger names have no '_')
    keys = sorted({(*p["run"].split("_", 1), p["action"]) for p in prop if p["label"].startswith("p")})
    for ledger, variant, action in keys:
        sel = [p for p in prop if p["run"] == f"{ledger}_{variant}" and p["action"] == action
               and p["label"].startswith("p")]
        for metric in ("confirm_s", "seen_s", "installed_s"):
            st = stats([p[metric] for p in sel])
            summ.append({"ledger": ledger, "variant": variant, "action": action, "metric": metric,
                         "attempts": len(sel),
                         "failed": sum(1 for p in sel if not p["ok"]), **{k: st.get(k) for k in
                         ("n", "mean", "std", "min", "median", "p95", "max")}})
    with open(out / "propagation_summary.csv", "w", newline="") as f:
        fields = ["ledger", "variant", "action", "metric", "attempts", "failed", "n", "mean", "std", "min", "median",
                  "p95", "max"]
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(summ)
    md = ["| ledger | variant | action | metric | n | mean (s) | std | min | median | p95 | max | failed |",
          "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    fmt = lambda v: "" if v is None else f"{v:.3f}"
    for s in summ:
        md.append(f"| {s['ledger']} | {s['variant']} | {s['action']} | {s['metric']} | {s['n'] or 0} | {fmt(s['mean'])} | {fmt(s['std'])} | "
                  f"{fmt(s['min'])} | {fmt(s['median'])} | {fmt(s['p95'])} | {fmt(s['max'])} | {s['failed']} |")
    (out / "propagation_summary.md").write_text("\n".join(md) + "\n")
    print((out / "scenarios.md").read_text())
    print((out / "propagation_summary.md").read_text())
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())

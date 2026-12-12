#!/usr/bin/env python3
"""LaTeX tables of the Pk-IOTA paper, from the campaign results.

Reads the summaries the analyzers write (per_run.csv, summary.csv,
results.jsonl, propagation_summary.csv, ...) under tests/TESTBEDS and writes
one .tex file per table into OUT_DIR. Every number in the paper comes from
these files; nothing is typed by hand.

usage: paper_tables.py --results tests/TESTBEDS --campaign campaign_20261120 \
         --tag 20261120 --overhead-tag main_20261120 --out paper/tables

--tag selects the certificate-size sweep, --overhead-tag the overhead runs of
the three testbeds (main_20261120: the long runs, 4 h or the whole Maynard
trace, that the paper reports).
"""
import argparse
import csv
import json
import math
import statistics as st
from collections import defaultdict
from pathlib import Path

# Names used in the paper (ablation: FWD, PAF, SRC; reference: RCE, MCE)
NAMES = {"ip_forward": "FWD", "opcua_forward": "PAF", "extraction": "SRC",
         "extraction_v2": "RCE", "sender_check_v2": "MCE"}
ORDER = ["ip_forward", "opcua_forward", "extraction", "extraction_v2", "sender_check_v2"]


def rows(path):
    with open(path, newline="") as fh:
        return list(csv.DictReader(fh))


def f3(x):
    return "--" if x is None or (isinstance(x, float) and math.isnan(x)) else f"{x:.3f}"


def t_p_value(t, df):
    """Two-sided p-value of Student's t (regularized incomplete beta)."""
    if df <= 0 or math.isnan(t):
        return float("nan")
    x = df / (df + t * t)
    return _betainc(df / 2, 0.5, x)


def _betainc(a, b, x):
    # continued fraction (Numerical Recipes), enough for p-values
    if x <= 0:
        return 0.0
    if x >= 1:
        return 1.0
    lbeta = math.lgamma(a + b) - math.lgamma(a) - math.lgamma(b)
    front = math.exp(math.log(x) * a + math.log(1 - x) * b + lbeta) / a
    f, c, d = 1.0, 1.0, 0.0
    for i in range(200):
        m = i // 2
        if i == 0:
            num = 1.0
        elif i % 2 == 0:
            num = (m * (b - m) * x) / ((a + 2 * m - 1) * (a + 2 * m))
        else:
            num = -((a + m) * (a + b + m) * x) / ((a + 2 * m) * (a + 2 * m + 1))
        d = 1 + num * d
        d = 1 / d if abs(d) > 1e-30 else 1e30
        c = 1 + num / c if abs(c) > 1e-30 else 1e30
        f *= c * d
        if abs(1 - c * d) < 1e-10:
            break
    return front * (f - 1)


def per_run_means(path, cls, dims=()):
    """{(dims..., variant): [(mean, p99), ...]} over runs."""
    out = defaultdict(list)
    for r in rows(path):
        if r["traffic_class"] != cls or r["latency_mean_ms"] in ("", "nan"):
            continue
        key = tuple(r[d] for d in dims) + (r["variant"],)
        out[key].append((float(r["latency_mean_ms"]), float(r["latency_p99_ms"])))
    return out


def paired_delta(path, cls, base, cand, dims=()):
    """Paired difference of per-run means (cand - base): mean, CI95, p."""
    by = defaultdict(dict)
    for r in rows(path):
        if r["traffic_class"] != cls or r["latency_mean_ms"] in ("", "nan"):
            continue
        k = (r["run_index"],) + tuple(r[d] for d in dims if d != "variant")
        by[k][r["variant"]] = float(r["latency_mean_ms"])
    d = [v[cand] - v[base] for v in by.values() if base in v and cand in v]
    if len(d) < 2:
        return None
    m, s = st.mean(d), st.stdev(d)
    n = len(d)
    tcrit = {1: 12.706, 2: 4.303, 3: 3.182, 4: 2.776, 5: 2.571, 6: 2.447, 7: 2.365, 8: 2.306, 9: 2.262,
             10: 2.228, 11: 2.201, 12: 2.179}.get(n - 1, 1.96)
    half = tcrit * s / math.sqrt(n)
    p = t_p_value(m / (s / math.sqrt(n)) if s > 0 else float("inf"), n - 1) if s > 0 else 0.0
    return m, m - half, m + half, p, n


def table_overhead(res, tag, out):
    """Per-packet latency on OPN-with-certificate and steady-state traffic,
    per testbed and data plane, with the paired difference to PAF."""
    testbeds = [("Maynard", res / f"maynard_overhead_{tag}/per_run.csv", ()),
                ("OT-Security", res / f"otsec_overhead_{tag}/per_run.csv", ()),
                ("MOTRA", res / f"motra_overhead_{tag}/per_run.csv", ("switch",))]
    lines = [r"\begin{tabular}{@{}llrrrrl@{}}", r"\toprule",
             r"Testbed & Data plane & \multicolumn{2}{c}{OPN with certificate} & \multicolumn{2}{c}{Steady state} & $\Delta$ vs.\ PAF, steady state \\",
             r"\cmidrule(lr){3-4}\cmidrule(lr){5-6}",
             r" & & Mean & P99 & Mean & P99 & mean [95\% CI] \\", r"\midrule"]
    for name, path, dims in testbeds:
        if not path.exists():
            continue
        opn = per_run_means(path, "opcua_opn_cert", dims)
        oth = per_run_means(path, "opcua_other", dims)
        for i, v in enumerate(ORDER):
            a = [x for k, xs in opn.items() if k[-1] == v for x in xs]
            b = [x for k, xs in oth.items() if k[-1] == v for x in xs]
            if not a and not b:
                continue
            delta = paired_delta(path, "opcua_other", "opcua_forward", v, dims) if v != "opcua_forward" else None
            dtxt = "--" if delta is None else f"${delta[0]:+.3f}\\,[{delta[1]:.3f},\\,{delta[2]:.3f}]$"
            lines.append(f"{name if i == 0 else ''} & {NAMES[v]} & "
                         f"{f3(st.mean(x[0] for x in a)) if a else '--'} & {f3(st.mean(x[1] for x in a)) if a else '--'} & "
                         f"{f3(st.mean(x[0] for x in b)) if b else '--'} & {f3(st.mean(x[1] for x in b)) if b else '--'} & {dtxt} \\\\")
        lines.append(r"\addlinespace")
    lines[-1] = r"\bottomrule"
    lines.append(r"\end{tabular}")
    (out / "tab_overhead.tex").write_text("\n".join(lines) + "\n")


def table_certsize(res, tag, out):
    """OPN latency by RSA key size and MTU (first segment and continuation)."""
    lines = [r"\begin{tabular}{@{}rr" + "r" * 5 + r"@{}}", r"\toprule",
             r"MTU & Key (bit) & " + " & ".join(NAMES[v] for v in ORDER) + r" \\", r"\midrule"]
    for mtu in ("1500", "9000"):
        path = res / f"cert_size_overhead_{tag}_mtu{mtu}/per_run.csv"
        if not path.exists():
            continue
        opn = per_run_means(path, "opcua_opn_cert", ("key_bits",))
        cont = per_run_means(path, "opcua_opn_cont", ("key_bits",))
        for kb in ("1024", "2048", "3072", "4096"):
            cells = []
            for v in ORDER:
                a = opn.get((kb, v))
                c = cont.get((kb, v))
                if not a:
                    cells.append("--")
                    continue
                txt = f3(st.mean(x[0] for x in a))
                if c:
                    txt += f" + {f3(st.mean(x[0] for x in c))}"
                cells.append(txt)
            lines.append(f"{mtu if kb == '1024' else ''} & {kb} & " + " & ".join(cells) + r" \\")
        lines.append(r"\addlinespace")
    lines[-1] = r"\bottomrule"
    lines.append(r"\end{tabular}")
    (out / "tab_certsize.tex").write_text("\n".join(lines) + "\n")


# End-to-end scenarios shown in the paper: (id, label, kind). The cell says
# whether the event of the row happened ("yes"/"no"); the run_pkiota_e2e.sh
# outcomes ok/fail/refused/rejected map to it. E12 (the server itself refuses
# SecurityPolicy None) and G1 (web interface) are not about the data plane.
E2E_ROWS = [
    ("Certificate lifecycle", None),
    ("E1", "Session with an empty ledger"),
    ("E2", "Session after issuance of both certificates"),
    ("E2b", "\\quad the same, OPN split into 536-byte segments"),
    ("E6", "New session after revocation of the client certificate"),
    ("E6b", "Open session kept across a renewal after the revocation"),
    ("E7", "Session with a new client certificate after a revocation"),
    ("E7r", "Re-issuance of a revoked certificate accepted"),
    ("E8", "Session after the expiry recorded on the ledger"),
    ("E9", "Rogue client whose issuance a non-administrator attempted: session$^{a}$"),
    ("W1", "Certificate with a 1024-bit RSA key installed"),
    ("A1", "Session with a certificate issued by a new administrator$^{a}$"),
    ("A1old", "Issuance by the former administrator accepted$^{a}$"),
    ("Attacks", None),
    ("E3", "Rogue server: session"),
    ("E4", "Rogue client: session"),
    ("E11", "Rogue client: OPN delivered to the server"),
    ("E5", "Middleperson with rogue certificates: session"),
    ("E10a", "Rogue client advertising MSS 536: session"),
    ("E10b", "Rogue server on port 4841: session"),
    ("E10c", "Rogue server advertising MSS 536: session"),
    ("Robustness", None),
    ("D1", "Session after a 30~s SYN flood from the adversary"),
    ("D2", "\\quad the same, with spoofed source addresses"),
    ("R1legit", "Session after a controller restart"),
    ("R1rogue", "Rogue client after a controller restart: session"),
    ("R1held", "Open session kept across a controller restart"),
    ("R2legit", "Session after a switch restart"),
    ("R2rogue", "Rogue client after a switch restart: session"),
]
E2E_VARIANTS = ["ip_forward", "extraction", "extraction_v2", "sender_check_v2"]
YES = {"ok": "yes", "fail": "no", "refused": "no", "rejected": "no"}


def table_e2e(res, campaign, out):
    """Outcome of every end-to-end scenario per data plane. The outcome must
    be the same with every ledger, and must match the expected one."""
    path = res / campaign / "e2e/scenarios.csv"
    if not path.exists():
        return
    obs, ledgers, bad = defaultdict(set), defaultdict(set), []
    for r in rows(path):
        obs[(r["scenario"], r["variant"])].add(r["observed"])
        ledgers[r["scenario"]].add(r["ledger"])
        if r["pass"] != "True":
            bad.append(r)
    if bad:
        raise SystemExit(f"{path}: {len(bad)} scenario outcomes differ from the expected ones")
    lines = [r"\begin{tabular}{@{}l" + "c" * len(E2E_VARIANTS) + r"@{}}", r"\toprule",
             "Event & " + " & ".join(NAMES[v] for v in E2E_VARIANTS) + r" \\", r"\midrule"]
    n = 0
    for sid, label in E2E_ROWS:
        if label is None:
            if not lines[-1].endswith(r"\midrule"):
                lines.append(r"\addlinespace")
            lines.append(rf"\multicolumn{{{1 + len(E2E_VARIANTS)}}}{{@{{}}l}}{{\emph{{{sid}}}}} \\")
            continue
        cells = []
        for v in E2E_VARIANTS:
            o = obs.get((sid, v), set())
            if len(o) != 1:
                raise SystemExit(f"{sid}/{v}: outcomes {o or 'missing'}")
            cells.append(YES[o.pop()])
        n += len(E2E_VARIANTS) * len(ledgers[sid])
        lines.append(f"{label} & " + " & ".join(cells) + r" \\")
    lines += [r"\bottomrule", r"\end{tabular}"]
    (out / "tab_e2e.tex").write_text("\n".join(lines) + "\n")
    print(f"tab_e2e: {n} outcomes in the rows shown, all as expected")


def table_propagation(res, campaign, out):
    """Delay from the administrator's transaction to its confirmation and to
    the installation on the switch, per ledger, data plane and action."""
    srcs = [(res / campaign / "e2e/propagation_summary.csv", {"file": "File", "evm": "EVM (local)", "move": "Move (local)"}),
            (res / campaign / "e2e_testnet/propagation_summary.csv", {"evm-testnet": "EVM testnet", "move-testnet": "Move testnet"})]
    stats = {}
    for path, names in srcs:
        if not path.exists():
            continue
        for r in rows(path):
            if r["ledger"] in names and r["variant"] in NAMES:
                stats[(names[r["ledger"]], r["variant"], r["action"], r["metric"])] = r
    lines = [r"\begin{tabular}{@{}lllrrrrrr@{}}", r"\toprule",
             r"Ledger & Data plane & Action & $n$ & \multicolumn{2}{c}{Confirmation} & \multicolumn{3}{c}{Installed on the switch} \\",
             r"\cmidrule(lr){5-6}\cmidrule(lr){7-9}",
             r" & & & & Mean & P95 & Mean & P95 & Max \\", r"\midrule"]
    first = True
    for ledger in ["File", "EVM (local)", "Move (local)", "EVM testnet", "Move testnet"]:
        shown = False
        for v in ORDER:
            for action in ("issue", "revoke"):
                c, i = stats.get((ledger, v, action, "confirm_s")), stats.get((ledger, v, action, "installed_s"))
                if not c or not i:
                    continue
                if not shown and not first:
                    lines.append(r"\addlinespace")
                if int(i["failed"]):
                    raise SystemExit(f"{ledger}/{v}/{action}: {i['failed']} failed propagations")
                conf = "-- & --" if ledger == "File" else f"{float(c['mean']):.2f} & {float(c['p95']):.2f}"
                lines.append(f"{ledger if not shown else ''} & {NAMES[v] if action == 'issue' else ''} & {action} & {i['n']} & "
                             f"{conf} & "
                             f"{float(i['mean']):.2f} & {float(i['p95']):.2f} & {float(i['max']):.2f} \\\\")
                shown, first = True, False
    lines += [r"\bottomrule", r"\end{tabular}"]
    (out / "tab_propagation.tex").write_text("\n".join(lines) + "\n")


def table_scale(res, campaign, out):
    """Trusted-set size against installation time, session setup and the
    controller's restart and memory (file ledger)."""
    data = {}
    for v in ("extraction_v2", "sender_check_v2"):
        path = res / campaign / f"scale/file_{v}/scale.csv"
        if path.exists():
            data[v] = {r["size"]: r for r in rows(path)}
    if not data:
        return
    cols = [("install_s", "Install (s)", "{:.1f}"), ("session_median_ms", "Session (ms)", "{:.0f}"),
            ("restart_ready_s", "Restart (s)", "{:.1f}"), ("ctl_mem_mb", "Memory (MB)", "{:.0f}")]
    lines = [r"\begin{tabular}{@{}r" + "r" * len(cols) * len(data) + r"@{}}", r"\toprule",
             "Trusted & " + " & ".join(rf"\multicolumn{{{len(cols)}}}{{c}}{{{NAMES[v]}}}" for v in data) + r" \\",
             "".join(rf"\cmidrule(lr){{{2 + k * len(cols)}-{1 + (k + 1) * len(cols)}}}" for k in range(len(data))),
             "certificates & " + " & ".join(c[1] for _ in data for c in cols) + r" \\", r"\midrule"]
    for size in ("10", "100", "1000", "10000"):
        cells = []
        for v, d in data.items():
            r = d.get(size)
            if r and int(r["sessions_ok"]) != 10:
                raise SystemExit(f"scale {v} {size}: {r['sessions_ok']}/10 sessions")
            cells += [fmt.format(float(r[k])) if r else "--" for k, _, fmt in cols]
        lines.append(f"{int(size):,}".replace(",", "\\,") + " & " + " & ".join(cells) + r" \\")
    lines += [r"\bottomrule", r"\end{tabular}"]
    (out / "tab_scale.tex").write_text("\n".join(lines) + "\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--results", default="tests/TESTBEDS")
    ap.add_argument("--campaign", default="campaign_20261120")
    ap.add_argument("--tag", default="20261120")
    ap.add_argument("--overhead-tag", default="main_20261120")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    res, out = Path(a.results), Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    table_overhead(res, a.overhead_tag, out)
    table_certsize(res, a.tag, out)
    table_e2e(res, a.campaign, out)
    table_propagation(res, a.campaign, out)
    table_scale(res, a.campaign, out)
    for f in sorted(out.glob("*.tex")):
        print(f"--- {f}\n{f.read_text()}")


if __name__ == "__main__":
    main()

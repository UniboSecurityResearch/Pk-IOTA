#!/usr/bin/env python3
"""Figures of the Pk-IOTA paper, from the campaign results (style of the
boxplots of the original paper: horizontal boxes with the samples jittered).

usage: paper_figures.py --campaign tests/TESTBEDS/campaign_20261120 --out paper/figs
Writes fig_propagation.pdf, fig_throughput.pdf and fig_scale.pdf when their
inputs exist.
"""
import argparse
import csv
import random
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

NAMES = {"ip_forward": "FWD", "opcua_forward": "PAF", "extraction": "SRC",
         "extraction_v2": "RCE", "sender_check_v2": "MCE"}
COLORS = {"FWD": "#9e9e9e", "PAF": "#6b8fc9", "SRC": "#e0a458", "RCE": "#3a7d44", "MCE": "#b23a48"}
LEDGERS = [("file", "file (no chain)"), ("evm", "EVM, local (anvil)"), ("move", "IOTA L1, local"),
           ("evm-testnet", "IOTA EVM L2 testnet"), ("move-testnet", "IOTA L1 testnet")]
plt.rcParams.update({"font.size": 9, "axes.spines.top": False, "axes.spines.right": False,
                     "pdf.fonttype": 42, "ps.fonttype": 42})


def rows(p):
    with open(p, newline="") as fh:
        return list(csv.DictReader(fh))


def boxes(ax, data, labels, colors, xlabel):
    """Horizontal boxplots with the jittered samples (as Figures 9-10 of v3)."""
    pos = list(range(len(data), 0, -1))
    bp = ax.boxplot(data, positions=pos, orientation="horizontal", widths=0.55, patch_artist=True, showfliers=False,
                    medianprops={"color": "black", "linewidth": 1})
    for b, c in zip(bp["boxes"], colors):
        b.set_facecolor(c)
        b.set_alpha(0.75)
    rnd = random.Random(1)
    for y, d, c in zip(pos, data, colors):
        ax.scatter(d, [y + rnd.uniform(-0.22, 0.22) for _ in d], s=2, color=c, alpha=0.5, linewidths=0)
    ax.set_yticks(pos, labels)
    ax.set_xlabel(xlabel)
    ax.grid(axis="x", alpha=0.4)


def fig_propagation(camp, out):
    """Delay from the administrator's transaction to the switch (installed /
    removed), per ledger and action."""
    samples = defaultdict(list)
    for sub in ("e2e", "e2e_testnet"):
        p = camp / sub / "propagation.csv"
        if not p.exists():
            continue
        for r in rows(p):
            if r["ok"] != "True" or not r["installed_s"] or not r["label"].startswith("p"):
                continue
            ledger = r["run"].split("_", 1)[0]   # file, evm, move, evm-testnet, move-testnet
            samples[(ledger, r["action"])].append(float(r["installed_s"]))
    if not samples:
        return
    fig, axes = plt.subplots(1, 2, figsize=(7.2, 2.8), sharey=True)
    for ax, action in zip(axes, ("issue", "revoke")):
        data, labels, colors = [], [], []
        for key, name in LEDGERS:
            d = samples.get((key, action))
            if d:
                data.append(d)
                labels.append(name)
                colors.append("#6b8fc9" if "testnet" in key else "#9ec5e8")
        boxes(ax, data, labels, colors, f"{action}: transaction to switch (s)")
    fig.tight_layout()
    fig.savefig(out / "fig_propagation.pdf")
    plt.close(fig)


def fig_throughput(camp, out):
    """Delivered fraction and median latency against the offered rate."""
    p = camp / "throughput" / "throughput.csv"
    if not p.exists():
        return
    data = defaultdict(list)
    for r in rows(p):
        if r["traffic_class"].startswith("opcua_all"):
            data[(r["workload"], r["variant"])].append((int(r["offered_pps"]), float(r["delivered_pct"] or 0),
                                                       float(r["latency_median_ms"] or 0)))
    fig, axes = plt.subplots(1, 2, figsize=(7.2, 2.6))
    for ax, wl in zip(axes, ("churn", "steady")):
        for v, name in NAMES.items():
            pts = sorted(data.get((wl, v), []))
            if pts:
                ax.plot([x for x, _, _ in pts], [d for _, d, _ in pts], marker="o", ms=3, label=name,
                        color=COLORS[name])
        ax.set_xscale("log")
        ax.set_xlabel("offered load (packets/s)")
        ax.set_ylabel("delivered (%)")
        ax.set_title({"churn": "handshake-only connections", "steady": "connections with 10 MSG pairs"}[wl],
                     fontsize=9)
        ax.grid(alpha=0.4)
    axes[0].legend(fontsize=8, frameon=False)
    fig.tight_layout()
    fig.savefig(out / "fig_throughput.pdf")
    plt.close(fig)


def fig_scale(camp, out):
    """Installation time and controller restart time against the trusted-set size."""
    series = {}
    for v in ("extraction_v2", "sender_check_v2"):
        p = camp / "scale" / f"file_{v}" / "scale.csv"
        if p.exists():
            series[NAMES[v]] = rows(p)
    if not series:
        return
    fig, axes = plt.subplots(1, 2, figsize=(7.2, 2.6))
    for name, rs in series.items():
        n = [int(r["size"]) for r in rs]
        axes[0].plot(n, [float(r["install_rate_per_s"]) for r in rs], marker="o", ms=3, label=name,
                     color=COLORS[name])
        axes[1].plot(n, [float(r["restart_ready_s"]) for r in rs], marker="o", ms=3, label=name,
                     color=COLORS[name])
    for ax, yl in zip(axes, ("certificates installed per second", "controller restart to resync (s)")):
        ax.set_xscale("log")
        ax.set_xlabel("trusted certificates")
        ax.set_ylabel(yl)
        ax.grid(alpha=0.4)
    axes[0].legend(fontsize=8, frameon=False)
    fig.tight_layout()
    fig.savefig(out / "fig_scale.pdf")
    plt.close(fig)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--campaign", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    camp, out = Path(a.campaign), Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    fig_propagation(camp, out)
    fig_throughput(camp, out)
    fig_scale(camp, out)
    print(sorted(p.name for p in out.glob("fig_*.pdf")))


if __name__ == "__main__":
    main()

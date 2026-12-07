#!/usr/bin/env python3
"""CPU and memory of the lab devices (Q3), from the containers.txt files that
lib_host_load.sh writes next to every host_load.txt.

Each line: "<UTC> <container name> cpu_us=<cumulative> mem_bytes=<current>".
Between two samples of a container the CPU use is the increase of cpu_us
over the elapsed time, in % of one CPU. Kathara names containers
kathara_<user>_<device>_<lab hash>; the device name is reported.

usage: analyze_resources.py OUT.csv [--label-depth N] containers.txt ...
  The label of a file is the path of its directory, last N components
  (default 1), e.g. the unit or run name.
"""
import argparse
import csv
import re
import statistics as st
from collections import defaultdict
from datetime import datetime
from pathlib import Path

LINE = re.compile(r"^(\S+) (\S+) cpu_us=(\d+) mem_bytes=(\d+)$")


def device(name):
    parts = name.split("_")
    # kathara_<user>_<device>_<hash>: the device may contain underscores
    return "_".join(parts[2:-1]) if name.startswith("kathara_") and len(parts) >= 4 else name


def load(path):
    series = defaultdict(list)
    for line in Path(path).read_text().splitlines():
        m = LINE.match(line.strip())
        if not m:
            continue
        t = datetime.strptime(m.group(1), "%Y-%m-%dT%H:%M:%SZ").timestamp()
        series[device(m.group(2))].append((t, int(m.group(3)), int(m.group(4))))
    return series


def summarize(samples):
    samples.sort()
    cpu = []
    for (t0, c0, _), (t1, c1, _) in zip(samples, samples[1:]):
        if t1 > t0 and c1 >= c0:
            cpu.append(100.0 * (c1 - c0) / ((t1 - t0) * 1e6))
    mem = [m / 1048576 for _, _, m in samples]
    return {
        "samples": len(samples),
        "cpu_mean_pct": round(st.mean(cpu), 2) if cpu else "",
        "cpu_max_pct": round(max(cpu), 2) if cpu else "",
        "mem_mean_mb": round(st.mean(mem), 1) if mem else "",
        "mem_max_mb": round(max(mem), 1) if mem else "",
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("out")
    ap.add_argument("files", nargs="+")
    ap.add_argument("--label-depth", type=int, default=1)
    a = ap.parse_args()
    rows = []
    for f in a.files:
        label = "/".join(Path(f).parent.parts[-a.label_depth:])
        for dev, samples in sorted(load(f).items()):
            rows.append({"label": label, "device": dev, **summarize(samples)})
    with open(a.out, "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=["label", "device", "samples", "cpu_mean_pct", "cpu_max_pct",
                                           "mem_mean_mb", "mem_max_mb"])
        w.writeheader()
        w.writerows(rows)
    for r in rows:
        print(f"{r['label']:40} {r['device']:12} cpu {r['cpu_mean_pct']}% (max {r['cpu_max_pct']}%) "
              f"mem {r['mem_mean_mb']} MB (max {r['mem_max_mb']})")


if __name__ == "__main__":
    main()

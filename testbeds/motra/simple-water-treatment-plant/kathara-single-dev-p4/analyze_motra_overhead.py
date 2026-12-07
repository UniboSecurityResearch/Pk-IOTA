#!/usr/bin/env python3
"""Analyze MOTRA overhead captures."""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))

from generic_overhead_analyzer import build_arg_parser, discover_switches, run_report


PORT = 4840
SWITCHES = ("s_it", "s_plc", "s_ot", "s_lsensor")


def main() -> int:
    parser = build_arg_parser("Analyze MOTRA OPC UA/P4 overhead captures.")
    args = parser.parse_args()

    input_dir = Path(args.input_dir)
    output_dir = Path(args.output_dir) if args.output_dir else input_dir
    records = discover_switches(input_dir, SWITCHES)
    ok = run_report(
        title="MOTRA Overhead Report",
        input_dir=input_dir,
        output_dir=output_dir,
        port=PORT,
        records=records,
        dim_names=("switch",),
        fail_on_quality=args.fail_on_quality,
        max_drop_pct=args.max_drop_pct,
        max_rst_pct=args.max_rst_pct,
        require_extraction_opn_cert=args.require_extraction_opn_cert,
        require_same_ingress=args.require_same_ingress,
        max_opn_cert_unmatched=args.max_opn_cert_unmatched,
        include_failed_runs=args.include_failed_runs,
        skip_start_s=args.skip_start_sec,
    )
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())

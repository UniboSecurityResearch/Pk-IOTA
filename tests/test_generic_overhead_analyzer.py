import contextlib
import csv
import io
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "testbeds"))
sys.path.insert(0, str(ROOT / "tests"))

from generic_overhead_analyzer import (  # noqa: E402
    CaptureRecord,
    DELTA_PAIRS,
    VARIANTS,
    discover_cert_size,
    is_failed_run,
    load_failed_runs,
    not_applicable_runs,
    run_report,
)
from test_common_pcap_analysis import opn_payload, tcp_frame, write_pcap  # noqa: E402


def write_capture(variant_dir, *, drop_opn_cert=False):
    """1000 plain packets + 2 certificate-bearing OPNs through the switch."""
    variant_dir.mkdir(parents=True)
    ingress, egress = [], []
    for i in range(1000):
        frame = tcp_frame(b"msg%04d" % i, ts_id=i + 1)
        ingress.append((1.0 + i * 0.01, frame))
        egress.append((1.0003 + i * 0.01, frame))
    for j in range(2):
        frame = tcp_frame(opn_payload(cert=b"cert%d" % j), ts_id=5000 + j)
        ingress.append((20.0 + j, frame))
        if not drop_opn_cert:
            egress.append((20.0005 + j, frame))
    write_pcap(variant_dir / "s1_eth0_in.pcap", ingress)
    write_pcap(variant_dir / "s1_eth1_out.pcap", egress)


def quality_rows(out_dir):
    with (out_dir / "quality.csv").open(newline="") as f:
        return list(csv.DictReader(f))


class GenericOverheadAnalyzerTests(unittest.TestCase):
    def test_failed_runs_matching(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            (root / "failed_runs.txt").write_text(
                "run=2 key_bits=2048 variant=extraction\nrun=3 variant=forward\n"
            )
            failed = load_failed_runs(root)
            rec = lambda run, variant, dims: CaptureRecord(run, variant, dims, (), ())  # noqa: E731
            self.assertTrue(is_failed_run(rec(2, "extraction", (("key_bits", "2048"),)), failed))
            self.assertFalse(is_failed_run(rec(2, "extraction", (("key_bits", "4096"),)), failed))
            self.assertFalse(is_failed_run(rec(2, "ip_forward", (("key_bits", "2048"),)), failed))
            # No dimension in the entry: every switch of that run/variant is excluded.
            self.assertTrue(is_failed_run(rec(3, "opcua_forward", (("switch", "s_plc"),)), failed))
            self.assertEqual(load_failed_runs(root / "missing"), [])

    def test_failed_runs_are_excluded_and_cert_opn_drop_fails_quality(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td) / "campaign"
            for run in (1, 2):
                for variant in ("ip_forward", "opcua_forward", "extraction"):
                    write_capture(
                        root / f"run_{run:02d}" / "k2048" / variant,
                        drop_opn_cert=(run == 1 and variant == "extraction"),
                    )
            (root / "failed_runs.txt").write_text("run=2 key_bits=2048 variant=extraction\n")

            def report(out_dir, **kwargs):
                with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    return run_report(
                        title="t",
                        input_dir=root,
                        output_dir=out_dir,
                        port=4840,
                        records=discover_cert_size(root),
                        dim_names=("key_bits",),
                        fail_on_quality=True,
                        max_drop_pct=0.5,
                        require_extraction_opn_cert=True,
                        require_same_ingress=False,
                        **kwargs,
                    )

            out = Path(td) / "out"
            self.assertFalse(report(out))
            rows = {r["run_index"]: r for r in quality_rows(out)}
            # Run 2 extraction is excluded, run 1 extraction lost both cert OPNs:
            # 2/1002 packets (0.2%) is under max_drop_pct but must still fail.
            self.assertEqual(rows["2"]["variants_present"], "ip_forward,opcua_forward")
            self.assertEqual(rows["1"]["status"], "fail")
            self.assertIn("extraction:opn_cert_unmatched=2", rows["1"]["reasons"])
            self.assertNotIn("drop=", rows["1"]["reasons"])

            out_all = Path(td) / "out_all"
            report(out_all, include_failed_runs=True)
            rows = {r["run_index"]: r for r in quality_rows(out_all)}
            self.assertEqual(rows["2"]["variants_present"], "extraction,ip_forward,opcua_forward")
            self.assertEqual(rows["2"]["status"], "pass")

    def test_failed_session_fails_quality(self):
        # Session-based campaigns: one failed client session fails the run,
        # even when every packet went through the switch.
        with tempfile.TemporaryDirectory() as td:
            root = Path(td) / "campaign"
            for variant in ("ip_forward", "opcua_forward", "extraction"):
                vdir = root / "run_01" / "k2048" / variant
                write_capture(vdir)
                failed = 1 if variant == "ip_forward" else 0
                (vdir / "metadata.env").write_text(
                    f"variant={variant}\nsessions_total=30\nsessions_ok={30 - failed}\nsessions_fail={failed}\n"
                )
            out = Path(td) / "out"
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                ok = run_report(title="t", input_dir=root, output_dir=out, port=4840,
                                records=discover_cert_size(root), dim_names=("key_bits",),
                                fail_on_quality=True, max_drop_pct=0.0,
                                require_extraction_opn_cert=True, require_same_ingress=False,
                                metadata_fields=("sessions_ok", "sessions_fail"))
            self.assertFalse(ok)
            row = quality_rows(out)[0]
            self.assertEqual(row["status"], "fail")
            self.assertEqual(row["reasons"], "ip_forward:sessions_fail=1")

    def test_five_variants_deltas_and_not_applicable(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td) / "campaign"
            for variant in VARIANTS:
                if variant == "sender_check":
                    continue
                write_capture(root / "run_01" / "k4096" / variant)
            skipped = root / "run_01" / "k4096" / "sender_check"
            skipped.mkdir(parents=True)
            (skipped / "metadata.env").write_text("variant=sender_check\nnot_applicable=certificate_not_in_one_segment\n")
            self.assertEqual(not_applicable_runs(root), [("run_01/k4096/sender_check", "certificate_not_in_one_segment")])
            records = discover_cert_size(root)
            self.assertEqual(sorted(r.variant for r in records),
                             sorted(v for v in VARIANTS if v != "sender_check"))
            out = Path(td) / "out"
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                ok = run_report(title="t", input_dir=root, output_dir=out, port=4840, records=records,
                                dim_names=("key_bits",), fail_on_quality=True, max_drop_pct=0.0,
                                require_extraction_opn_cert=True, require_same_ingress=False)
            self.assertTrue(ok)
            with (out / "summary.csv").open(newline="") as f:
                pairs = {(r["baseline_variant"], r["candidate_variant"]): r for r in csv.DictReader(f)
                         if r["traffic_class"] == "opcua_opn_cert" and r["metric"] == "latency_mean_ms"}
            for pair in (("opcua_forward", "extraction_v2"), ("ip_forward", "extraction_v2"),
                         ("extraction", "extraction_v2"), ("opcua_forward", "sender_check")):
                self.assertIn(pair, DELTA_PAIRS)
                self.assertIn(pair, pairs)
            self.assertEqual(pairs[("opcua_forward", "extraction_v2")]["n_pairs"], "1")
            self.assertEqual(pairs[("opcua_forward", "sender_check")]["n_pairs"], "0")
            report = (out / "report.md").read_text()
            self.assertIn("Not applicable", report)
            self.assertIn("certificate_not_in_one_segment", report)
            # columns of the original reports are still there
            row = quality_rows(out)[0]
            self.assertIn("extraction_ingress_packets", row)
            self.assertEqual(row["sender_check_ingress_packets"], "missing")

    def test_checking_variant_without_certificates_fails_quality(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td) / "campaign"
            write_capture(root / "run_01" / "k2048" / "opcua_forward")
            # extraction_v2 capture without any certificate-bearing OPN
            vdir = root / "run_01" / "k2048" / "extraction_v2"
            vdir.mkdir(parents=True)
            frames = [(1.0 + i * 0.01, tcp_frame(b"msg%04d" % i, ts_id=i + 1)) for i in range(10)]
            write_pcap(vdir / "s1_eth0_in.pcap", frames)
            write_pcap(vdir / "s1_eth1_out.pcap", [(t + 0.0003, f) for t, f in frames])
            out = Path(td) / "out"
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                ok = run_report(title="t", input_dir=root, output_dir=out, port=4840,
                                records=discover_cert_size(root), dim_names=("key_bits",),
                                fail_on_quality=True, max_drop_pct=0.0,
                                require_extraction_opn_cert=True, require_same_ingress=False)
            self.assertFalse(ok)
            self.assertIn("extraction_v2:no_opn_cert", quality_rows(out)[0]["reasons"])


if __name__ == "__main__":
    unittest.main()

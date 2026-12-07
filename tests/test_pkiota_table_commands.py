import hashlib
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "testbeds"))
sys.path.insert(0, str(ROOT / "tests"))

from common_pcap_analysis import extract_sender_certificates, parse_opn  # noqa: E402
from pkiota_table_commands import CERT_BLOCK, LADDER_MAX, block_entries, der_prefix, ladder_keys, leaf_of  # noqa: E402
from test_common_pcap_analysis import opn_payload, tcp_frame, write_pcap  # noqa: E402

HELPER = ROOT / "testbeds" / "pkiota_table_commands.py"


def run_helper(*args):
    return subprocess.run([sys.executable, str(HELPER), *map(str, args)],
                          capture_output=True, text=True, check=False)


class LadderTests(unittest.TestCase):
    def test_ladder_rebuilds_the_certificate(self):
        for n in (1, 255, 256, 887, 917, 1132, 1388, 1654, LADDER_MAX):
            der = bytes((i * 7 + 1) % 256 for i in range(n))
            keys = ladder_keys(der)
            self.assertEqual(keys[0], n)
            self.assertEqual(len(keys), 1 + 7 + 8)
            widths = [256] * 7 + [128, 64, 32, 16, 8, 4, 2, 1]
            q, r = divmod(n, 256)
            present = [i < q for i in range(7)] + [bool(r & w) for w in widths[7:]]
            rebuilt = b"".join(k.to_bytes(w, "big") for k, w, p in zip(keys[1:], widths, present) if p)
            self.assertEqual(rebuilt, der)
            for k, p in zip(keys[1:], present):
                if not p:
                    self.assertEqual(k, 0)
        with self.assertRaises(ValueError):
            ladder_keys(b"x" * (LADDER_MAX + 1))


class HelperTests(unittest.TestCase):
    def test_der_pem_and_expectations(self):
        with tempfile.TemporaryDirectory() as td:
            der = bytes(range(256)) * 4 + b"tail"
            d = Path(td) / "a.der"
            d.write_bytes(der)
            import base64
            pem = Path(td) / "b.pem"
            pem.write_text("-----BEGIN CERTIFICATE-----\n" + base64.encodebytes(b"other").decode()
                           + "-----END CERTIFICATE-----\n")
            r = run_helper("--clear", "--sender", "--flow-policy", "1", d, pem, d)
            self.assertEqual(r.returncode, 0, r.stderr)
            lines = r.stdout.splitlines()
            self.assertEqual(lines[0], "table_set_default pkiota_flow_policy set_flow_policy 1")
            self.assertIn("table_clear thumbprint_table", lines)
            self.assertIn("table_clear sender_cert_table", lines)
            self.assertIn(f"table_add thumbprint_table NoAction 0x{hashlib.sha1(der).hexdigest()} =>", lines)
            self.assertIn(f"table_add thumbprint_table NoAction 0x{hashlib.sha1(b'other').hexdigest()} =>", lines)
            sender = [l for l in lines if l.startswith("table_add sender_cert_table")]
            self.assertEqual(len(sender), 2)  # duplicates removed
            self.assertEqual(len(sender[0].split()), 3 + 16 + 1)
            self.assertIn("# expect thumbprint_table 2", lines)
            self.assertIn("# expect sender_cert_table 2", lines)

    def test_too_large_for_sender_check(self):
        with tempfile.TemporaryDirectory() as td:
            d = Path(td) / "big.der"
            d.write_bytes(b"x" * 3000)
            self.assertNotEqual(run_helper("--sender", d).returncode, 0)
            self.assertEqual(run_helper(d).returncode, 0)

    def test_certificates_from_pcap(self):
        with tempfile.TemporaryDirectory() as td:
            pcap = Path(td) / "t.pcap"
            write_pcap(pcap, [
                (1.0, tcp_frame(opn_payload(cert=b"CERT-A"), ts_id=1)),
                (2.0, tcp_frame(opn_payload(cert=b"CERT-B"), ts_id=2)),
                (3.0, tcp_frame(opn_payload(cert=b"CERT-A"), ts_id=3)),
                # certificate longer than the segment: skipped
                (4.0, tcp_frame(opn_payload(cert=b"CERT-C")[:79], ts_id=4)),
            ])
            self.assertEqual(parse_opn(opn_payload(cert=b"CERT-A")).sender_certificate, b"CERT-A")
            self.assertEqual(extract_sender_certificates([pcap], 4840), [b"CERT-A", b"CERT-B"])
            r = run_helper("--pcap-port", 4840, "--sender", "--no-thumbprints", pcap)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("# expect thumbprint_table 0", r.stdout)
            self.assertIn("# expect sender_cert_table 2", r.stdout)
            self.assertNotIn("table_add thumbprint_table", r.stdout)


def fake_der(serial: bytes, body_len: int, outer_form=0x82) -> bytes:
    """A DER-shaped certificate prefix as sender_check_v2 reads it: SEQUENCE
    { SEQUENCE { [0] {INTEGER 2}, INTEGER serial, filler } }."""
    tbs_content = bytes.fromhex("a003020102") + bytes([0x02, len(serial)]) + serial + b"\x55" * body_len
    tbs = bytes([0x30, 0x82]) + len(tbs_content).to_bytes(2, "big") + tbs_content
    if outer_form == 0x82:
        return bytes([0x30, 0x82]) + len(tbs).to_bytes(2, "big") + tbs
    return bytes([0x30, 0x81, len(tbs)]) + tbs


class SenderBlocksTests(unittest.TestCase):
    def test_prefix_and_blocks(self):
        der = fake_der(bytes.fromhex("00ff01"), 900)
        self.assertEqual(der_prefix(der), (len(der), 3, 0xFF01))
        cmds = block_entries(der, 5)
        self.assertEqual(cmds[0], f"table_add trusted_serial set_sender 3 0xff01 => 5 {len(der)}")
        blocks = [c for c in cmds if c.startswith("table_add cert_block")]
        self.assertEqual(len(blocks), (len(der) + CERT_BLOCK - 1) // CERT_BLOCK)
        rebuilt = b"".join(bytes.fromhex(c.split("=> 0x")[1]) for c in blocks)
        self.assertEqual(rebuilt, der)
        self.assertTrue(all(c.split()[3] == "5" and c.split()[4] == str(i) for i, c in enumerate(blocks)))
        short = fake_der(b"\x07", 100, outer_form=0x81)
        self.assertEqual(der_prefix(short)[0], len(short))

    def test_rejected(self):
        good = fake_der(b"\x01", 300)
        for bad in (b"", b"hello", good[:4] + b"\x30\x83" + good[6:],
                    good.replace(bytes.fromhex("a003020102"), bytes.fromhex("a003020101")),
                    fake_der(b"\x01" * 22, 300)):
            with self.assertRaises(ValueError):
                block_entries(bad, 1)
        with self.assertRaises(ValueError):
            block_entries(good + b"\x00", 1)  # trailing data
        with self.assertRaises(ValueError):
            block_entries(fake_der(b"\x01", 4200), 1)  # above 4096 bytes

    def test_chain_and_duplicate_serials(self):
        a, b, a2 = fake_der(b"\x0a", 500), fake_der(b"\x0b", 600), fake_der(b"\x0a", 700)
        self.assertEqual(leaf_of(a + b), a)
        with tempfile.TemporaryDirectory() as td:
            paths = []
            for n, der in (("a", a + b), ("b", b), ("a2", a2)):
                paths.append(Path(td) / f"{n}.der")
                paths[-1].write_bytes(der)
            r = run_helper("--clear", "--sender-blocks", *paths)
            self.assertEqual(r.returncode, 0, r.stderr)
            lines = r.stdout.splitlines()
            self.assertIn("table_clear trusted_serial", lines)
            self.assertIn("table_clear cert_block", lines)
            serials = [l for l in lines if l.startswith("table_add trusted_serial")]
            self.assertEqual(serials, [f"table_add trusted_serial set_sender 1 0xa => 1 {len(a)}",
                                       f"table_add trusted_serial set_sender 1 0xb => 2 {len(b)}"])
            self.assertIn("already used", r.stderr)
            n_blocks = sum(-(-len(x) // CERT_BLOCK) for x in (a, b))
            self.assertIn("# expect trusted_serial 2", lines)
            self.assertIn(f"# expect cert_block {n_blocks}", lines)
            self.assertIn("# expect thumbprint_table 3", lines)


if __name__ == "__main__":
    unittest.main()

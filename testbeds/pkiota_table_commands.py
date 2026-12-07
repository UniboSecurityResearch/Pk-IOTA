#!/usr/bin/env python3
"""Print the simple_switch_CLI commands that program the Pk-IOTA tables.

  pkiota_table_commands.py [--clear] [--sender | --sender-blocks] [--no-thumbprints]
                           [--flow-policy 0|1] [--pcap-port PORT] FILE...

FILE is a certificate (DER or PEM) or, with --pcap-port, a pcap whose OPN
messages carry the certificates (their SenderCertificate fields, when the
whole certificate is in one segment). For every distinct certificate:

  table_add thumbprint_table NoAction 0x<SHA-1 of the DER> =>
  table_add sender_cert_table NoAction <cert_len> <c256_0> ... <c1> =>   (--sender)
  table_add trusted_serial set_sender <serial_len> <serial> => <id> <len>  (--sender-blocks)
  table_add cert_block set_block <id> <k> => <block k of the DER>           (--sender-blocks)

The sender_cert_table key is the "ladder" of testbeds/p4src/README.md (same
rule as ladder_keys() in testbeds/p4tests/p4sec.py and LadderTokens() in the
controller): the length, seven 256-byte chunks, then the remainder in 128 ... 1
byte pieces; absent chunks are 0. Certificates above 2047 bytes cannot be
matched by sender_check and make the script fail.

--sender-blocks programs sender_check_v2 (same rules as blockEntries() in the
controller): trusted_serial maps the serialNumber of the leaf certificate
(content octets, as the P4 parser reads them) to an id (1, 2, ... in
command-line order) and the DER length; cert_block holds the DER in 256-byte
blocks, right aligned (the last one is shorter). For a SenderCertificate
followed by its CA chain only the leaf is used. Two certificates with the same
serial cannot both be trusted: the later one is left out, with a warning.

--flow-policy N adds `table_set_default pkiota_flow_policy set_flow_policy N`
(1: forward the payload of flows whose SYN the switch did not see, e.g. pcap
replays). The last lines are comments with the expected entry counts:
  # expect thumbprint_table <n>
  # expect sender_cert_table <n>
  # expect trusted_serial <n>
  # expect cert_block <n>
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import re
import sys
from pathlib import Path
from typing import Iterable, List, Tuple

LADDER_FULL = 7
LADDER_MAX = LADDER_FULL * 256 + 255

# sender_check_v2 (testbeds/p4src/pkiota_v2_core.p4, SENDER_BLOCKS)
CERT_BLOCK = 256
MAX_LEAF = 4096
DER_VERSION_3 = bytes.fromhex("a003020102")


def ladder_keys(der: bytes) -> List[int]:
    n = len(der)
    if n == 0 or n > LADDER_MAX:
        raise ValueError(f"certificate of {n} bytes: sender_cert_table holds 1..{LADDER_MAX}")
    keys, off = [n], 0
    for i in range(LADDER_FULL):
        if i < n // 256:
            keys.append(int.from_bytes(der[off:off + 256], "big"))
            off += 256
        else:
            keys.append(0)
    r = n % 256
    for size in (128, 64, 32, 16, 8, 4, 2, 1):
        if r & size:
            keys.append(int.from_bytes(der[off:off + size], "big"))
            off += size
        else:
            keys.append(0)
    assert off == n
    return keys


def der_prefix(der: bytes) -> Tuple[int, int, int]:
    """(leaf length, serial length, serial value) of a DER certificate, read
    exactly as the sender_check_v2 parser does: Certificate and tbsCertificate
    SEQUENCE headers in the 0x81/0x82 length forms, version [0] {INTEGER 2},
    serialNumber INTEGER of 1..21 content octets."""
    def seq(i: int) -> Tuple[int, int]:
        if len(der) < i + 3 or der[i] != 0x30:
            raise ValueError("not a DER SEQUENCE")
        if der[i + 1] == 0x82:
            return i + 4, int.from_bytes(der[i + 2:i + 4], "big") + 4
        if der[i + 1] == 0x81:
            return i + 3, der[i + 2] + 3
        raise ValueError("SEQUENCE length form not supported by sender_check_v2")

    i, leaf_len = seq(0)
    i, _ = seq(i)
    if der[i:i + 5] != DER_VERSION_3:
        raise ValueError("not an X.509 v3 certificate")
    i += 5
    if len(der) < i + 2 or der[i] != 0x02 or not 1 <= der[i + 1] <= 21:
        raise ValueError("serialNumber of 1..21 octets expected")
    n = der[i + 1]
    if len(der) < i + 2 + n:
        raise ValueError("truncated serialNumber")
    return leaf_len, n, int.from_bytes(der[i + 2:i + 2 + n], "big")


def leaf_of(der: bytes) -> bytes:
    """The leaf certificate of a SenderCertificate (OPC UA Part 6: the CA
    chain may follow it in the same ByteString)."""
    leaf_len = der_prefix(der)[0]
    if leaf_len > len(der):
        raise ValueError("certificate shorter than its DER length")
    return der[:leaf_len]


def block_entries(der: bytes, cid: int) -> List[str]:
    """trusted_serial and cert_block commands of one leaf certificate."""
    leaf_len, n, serial = der_prefix(der)
    if leaf_len != len(der):
        raise ValueError("trailing data after the certificate")
    if leaf_len > MAX_LEAF:
        raise ValueError(f"certificate of {leaf_len} bytes: sender_check_v2 holds at most {MAX_LEAF}")
    out = [f"table_add trusted_serial set_sender {n} {hex(serial)} => {cid} {leaf_len}"]
    for k in range(0, leaf_len, CERT_BLOCK):
        out.append(f"table_add cert_block set_block {cid} {k // CERT_BLOCK} => 0x{der[k:k + CERT_BLOCK].hex()}")
    return out


def read_certificate(path: Path) -> bytes:
    data = path.read_bytes()
    m = re.search(rb"-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----", data, re.S)
    if m:
        return base64.b64decode(b"".join(m.group(1).split()))
    return data


def pcap_certificates(paths: Iterable[Path], port: int) -> List[bytes]:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from common_pcap_analysis import extract_sender_certificates  # noqa: E402

    return extract_sender_certificates(list(paths), port)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("files", nargs="+")
    ap.add_argument("--clear", action="store_true", help="clear the tables first")
    ap.add_argument("--sender", action="store_true", help="also program sender_cert_table (sender_check)")
    ap.add_argument("--sender-blocks", action="store_true",
                    help="also program trusted_serial and cert_block (sender_check_v2)")
    ap.add_argument("--no-thumbprints", action="store_true", help="do not program thumbprint_table")
    ap.add_argument("--flow-policy", type=int, choices=(0, 1))
    ap.add_argument("--pcap-port", type=int, help="FILEs are pcaps: use the certificates of their OPNs")
    a = ap.parse_args()

    paths = [Path(f) for f in a.files]
    ders = pcap_certificates(paths, a.pcap_port) if a.pcap_port else [read_certificate(p) for p in paths]
    unique: List[bytes] = []
    for der in ders:
        if der and der not in unique:
            unique.append(der)
    if not unique:
        print("no certificate found", file=sys.stderr)
        return 1

    out: List[str] = []
    if a.flow_policy is not None:
        out.append(f"table_set_default pkiota_flow_policy set_flow_policy {a.flow_policy}")
    if a.clear and not a.no_thumbprints:
        out.append("table_clear thumbprint_table")
    if a.clear and a.sender:
        out.append("table_clear sender_cert_table")
    if a.clear and a.sender_blocks:
        out += ["table_clear trusted_serial", "table_clear cert_block"]
    if not a.no_thumbprints:
        for der in unique:
            out.append(f"table_add thumbprint_table NoAction 0x{hashlib.sha1(der).hexdigest()} =>")
    if a.sender:
        for der in unique:
            try:
                keys = ladder_keys(der)
            except ValueError as e:
                print(f"sender_check: {e}", file=sys.stderr)
                return 1
            out.append("table_add sender_cert_table NoAction " + " ".join(
                [str(keys[0])] + [hex(k) for k in keys[1:]]) + " =>")
    n_serials = n_blocks = 0
    if a.sender_blocks:
        serials = {}
        for der in unique:
            try:
                leaf = leaf_of(der)
                key = der_prefix(leaf)[1:]
                if key in serials:
                    print(f"sender_check_v2: serial {key[1]:#x} already used by certificate {serials[key]}, "
                          f"certificate {hashlib.sha1(leaf).hexdigest()} left out", file=sys.stderr)
                    continue
                cmds = block_entries(leaf, len(serials) + 1)
            except ValueError as e:
                print(f"sender_check_v2: {e}", file=sys.stderr)
                return 1
            serials[key] = hashlib.sha1(leaf).hexdigest()
            out += cmds
            n_serials += 1
            n_blocks += len(cmds) - 1
    out.append(f"# expect thumbprint_table {0 if a.no_thumbprints else len(unique)}")
    if a.sender:
        out.append(f"# expect sender_cert_table {len(unique)}")
    if a.sender_blocks:
        out.append(f"# expect trusted_serial {n_serials}")
        out.append(f"# expect cert_block {n_blocks}")
    print("\n".join(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

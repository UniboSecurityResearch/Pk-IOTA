#!/usr/bin/env python3
"""Count the OPC UA OpenSecureChannel messages of a pcap (Ethernet/IPv4/TCP),
split by security policy: `count_opn.py FILE.pcap [SRC_IP]` prints
{"opn": n, "with_certificate": n, "none_policy": n}. An OPN "with
certificate" is one whose SecurityPolicyUri is not ...#None (it carries a
SenderCertificate); None-policy OPNs are the GetEndpoints channels."""
import json
import socket
import struct
import sys


def packets(path):
    with open(path, "rb") as f:
        head = f.read(24)
        if len(head) < 24:
            return
        magic = struct.unpack("<I", head[:4])[0]
        end = "<" if magic in (0xA1B2C3D4, 0xA1B23C4D) else ">"
        while True:
            rec = f.read(16)
            if len(rec) < 16:
                return
            incl = struct.unpack(end + "IIII", rec)[2]
            yield f.read(incl)


def main():
    path = sys.argv[1]
    src = sys.argv[2] if len(sys.argv) > 2 else None
    out = {"opn": 0, "with_certificate": 0, "none_policy": 0}
    for p in packets(path):
        if len(p) < 34 or p[12:14] != b"\x08\x00" or p[23] != 6:
            continue
        ihl = (p[14] & 0x0F) * 4
        if src and socket.inet_ntoa(p[26:30]) != src:
            continue
        tcp = 14 + ihl
        payload = p[tcp + ((p[tcp + 12] >> 4) * 4):]
        if payload[:4] != b"OPNF" or len(payload) < 16:
            continue
        out["opn"] += 1
        n = struct.unpack("<i", payload[12:16])[0]
        uri = payload[16:16 + n] if 0 < n < 512 else b""
        if uri.endswith(b"#None"):
            out["none_policy"] += 1
        else:
            out["with_certificate"] += 1
    print(json.dumps(out))


if __name__ == "__main__":
    main()

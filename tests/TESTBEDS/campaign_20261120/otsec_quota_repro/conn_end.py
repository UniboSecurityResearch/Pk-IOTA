#!/usr/bin/env python3
"""How the TCP connections of one host end, from a tshark field dump.

usage: tshark -r X.pcap -T fields -e frame.time_relative -e ip.src -e tcp.srcport \
         -e ip.dst -e tcp.dstport -e tcp.flags.syn -e tcp.flags.ack -e tcp.flags.fin \
         -e tcp.flags.reset -e tcp.len | conn_end.py HOST_IP
For each connection (5-tuple): who opened it, the service port, whether each
side sent FIN or RST, and whether the host's own direction ended with its own
FIN/RST (the only event that released its slot in the first version).
"""
import collections
import sys

host = sys.argv[1]
conns = collections.OrderedDict()
for line in sys.stdin:
    f = line.rstrip("\n").split("\t")
    if len(f) < 10 or not f[2]:
        continue
    t, s, sp, d, dp = float(f[0]), f[1], f[2], f[3], f[4]
    syn, ack, fin, rst = (x == "1" or x == "True" for x in f[5:9])
    key = tuple(sorted([(s, sp), (d, dp)]))
    c = conns.setdefault(key, {"first": t, "last": t, "opener": None, "svc": None,
                               "host_fin": 0, "host_rst": 0, "peer_fin": 0, "peer_rst": 0,
                               "host_syn": 0, "peer_synack": 0, "host_data": 0})
    c["last"] = t
    mine = s == host
    if syn and not ack:
        c["opener"] = "host" if mine else "peer"
        c["svc"] = f"{d}:{dp}"
        if mine:
            c["host_syn"] += 1
    if syn and ack and not mine:
        c["peer_synack"] += 1
    if fin:
        c["host_fin" if mine else "peer_fin"] += 1
    if rst:
        c["host_rst" if mine else "peer_rst"] += 1
    if mine and f[9] not in ("", "0"):
        c["host_data"] += 1

dur = max((c["last"] for c in conns.values()), default=0)
print(f"{len(conns)} connections in {dur:.0f} s")
pattern = collections.Counter()
for c in conns.values():
    own_end = "own FIN/RST" if (c["host_fin"] or c["host_rst"]) else "NO own FIN/RST"
    peer = ("peer RST" if c["peer_rst"] else "peer FIN" if c["peer_fin"] else "peer silent")
    ans = "" if c["opener"] != "host" else (" answered" if c["peer_synack"] else " unanswered")
    pattern[(c["opener"], c["svc"], own_end, peer + ans)] += 1
for k, n in pattern.most_common():
    print(f"{n:6d}  opened by {k[0]:4s} to {k[1]}: {k[2]}, {k[3]}")

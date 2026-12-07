#!/usr/bin/env python3
"""Throughput and session churn of the Pk-IOTA data planes on bmv2.

Runs inside a kathara/p4 container (see run_throughput.sh), which owns two
veth pairs (t0-s0: clients, t1-s1: server) and simple_switch (log off).
tcpreplay, in another container that shares this network namespace, sends
a workload of complete OPC UA connections at a fixed packet rate; tcpdump on
the outer veth ends records what enters (-Q out) and leaves (-Q in) the
switch, and common_pcap_analysis matches the two.

Workloads (pcap + tcpprep cache, built by `prepare`):
  churn   N connections, each: SYN, SYN-ACK, HEL, ACK, OPN request (client
          certificate, receiver = server), OPN response (server certificate,
          receiver = client), FIN, FIN: every connection opens a secure
          channel, so the rate of OPN messages is a third of the packet rate
  steady  the same connections with K MSG request/response pairs each:
          mostly steady-state traffic
Clients use distinct IPv4 addresses (10.1.0.0/16) and one MAC address;
128 connections are interleaved, so 256 flow directions are tracked at once.

Subcommands: prepare | start VARIANT | capture-start TAG | capture-stop |
reset | stop | analyze.
"""
import argparse
import csv
import json
import os
import random
import signal
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))

from scapy.all import wrpcap  # noqa: E402

import opcua_wire as w  # noqa: E402
import p4sec  # noqa: E402

WORK = "/tmp/pkiota-tput"
STATE = os.path.join(WORK, "state.json")
SRV = w.Endpoint("00:00:00:00:00:02", "10.0.0.2", "fd00::2", 4840, "t1")
CLI_MAC = "00:00:00:00:00:01"
VARIANTS = {
    "ip_forward": {"src": "testbeds/1client_1server/s1/ip_forward.p4", "v2": False, "blocks": False,
                   "thumbs": False},
    "opcua_forward": {"src": "testbeds/1client_1server/s1/forward.p4", "v2": False, "blocks": False,
                      "thumbs": False},
    "extraction": {"src": "testbeds/1client_1server/s1/opcua_extraction.p4", "v2": False, "blocks": False,
                   "thumbs": True},
    "extraction_v2": {"src": "testbeds/p4src/extraction_v2.p4", "v2": True, "blocks": False, "thumbs": True},
    "sender_check_v2": {"src": "testbeds/p4src/sender_check_v2.p4", "v2": True, "blocks": True,
                        "thumbs": True},
}


def run(cmd, **kw):
    return p4sec.run(cmd, **kw)


def client(i):
    ip = f"10.1.{(i >> 8) & 255}.{i & 255}"
    return w.Endpoint(CLI_MAC, ip, f"fd00::1:{i:x}", 40000 + (i % 20000), "t0")


def connection(i, cli_cert, srv_cert, k):
    f = w.TcpFlow(client(i), SRV)
    frames = f.handshake() + f.cdata(w.hel()) + f.sdata(w.ack())
    frames += f.cdata(w.opn(cli_cert, p4sec.thumb(srv_cert), b"<REQ>", body_len=600)[0])
    frames += f.sdata(w.opn(srv_cert, p4sec.thumb(cli_cert), b"<RSP>", body_len=600)[0])
    for _ in range(k):
        frames += f.cdata(w.message(b"MSG", b"\x01\x00\x00\x00" + bytes(96)))
        frames += f.sdata(w.message(b"MSG", b"\x01\x00\x00\x00" + bytes(160)))
    frames += [(f.cli.iface, f._frame(True, f._tcp(True, "FA", f.cnext, f.snext)))]
    frames += [(f.srv.iface, f._frame(False, f._tcp(False, "FA", f.snext, (f.cnext + 1) & 0xFFFFFFFF)))]
    return frames


def interleave(conns, width):
    out = []
    for g in range(0, len(conns), width):
        group = [list(c) for c in conns[g:g + width]]
        while any(group):
            for c in group:
                if c:
                    out.append(c.pop(0))
    return out


def cmd_prepare(a):
    os.makedirs(WORK, exist_ok=True)
    os.makedirs(a.out, exist_ok=True)
    random.seed(20261120)
    p4sec.setup_links()
    srv_cert = p4sec.gen_cert(WORK, "server", 2048)
    cli_cert = p4sec.gen_cert(WORK, "client", 2048)
    meta = {"connections": a.connections, "msg_pairs": a.msg_pairs, "interleave": a.interleave,
            "server_cert_bytes": len(srv_cert), "client_cert_bytes": len(cli_cert), "workloads": {}}
    for name, k in (("churn", 0), ("steady", a.msg_pairs)):
        conns = [connection(i, cli_cert, srv_cert, k) for i in range(a.connections)]
        frames = interleave(conns, a.interleave)
        path = os.path.join(a.out, f"{name}.pcap")
        wrpcap(path, [p for _, p in frames])
        meta["workloads"][name] = {"packets": len(frames), "opn": 2 * a.connections,
                                   "connections": a.connections, "msg_pairs": k}
    with open(os.path.join(a.out, "workloads.json"), "w") as fh:
        json.dump(meta, fh, indent=1)
    json.dump({"certs": {"server": srv_cert.hex(), "client": cli_cert.hex()}}, open(STATE, "w"))
    print(json.dumps(meta))


def table_cmds(variant, st):
    srv, cli = bytes.fromhex(st["certs"]["server"]), bytes.fromhex(st["certs"]["client"])
    v = VARIANTS[variant]
    cmds = [f"table_add dmac_forward forward_to_port {SRV.mac} => 2",
            f"table_add dmac_forward forward_to_port {CLI_MAC} => 1"]
    if v["thumbs"]:
        cmds += [f"table_add thumbprint_table NoAction 0x{p4sec.thumb(c).hex()} =>" for c in (srv, cli)]
    if v["blocks"]:
        cmds += p4sec.block_entries(srv, 1) + p4sec.block_entries(cli, 2)
    if v["v2"]:
        cmds += ["table_set_default pkiota_policy set_policy 1 0",
                 "table_set_default pkiota_flow_policy set_flow_policy 0",
                 "table_set_default pkiota_flow_limits set_flow_limits 1024"]
    return cmds


def cmd_start(a):
    st = json.load(open(STATE))
    src = os.path.join(a.repo, VARIANTS[a.variant]["src"])
    js = os.path.join(WORK, f"{a.variant}.json")
    run(["p4c-bm2-ss", "-o", js, src])
    sw = p4sec.Switch(js, os.path.join(a.out, f"bmv2_{a.variant}.log"), False)
    sw.start()
    st["switch_pid"], st["variant"] = sw.proc.pid, a.variant
    json.dump(st, open(STATE, "w"))
    p4sec.Switch.cli(table_cmds(a.variant, st))


def cmd_reset(a):
    st = json.load(open(STATE))
    if VARIANTS[st["variant"]]["v2"]:
        regs = list(p4sec.FLOW_REGISTERS) + (p4sec.BLOCK_REGISTERS if VARIANTS[st["variant"]]["blocks"] else [])
        p4sec.Switch.cli([f"register_reset {r}" for r in regs] + ["counter_reset pkiota_events"])


def cmd_stop(a):
    st = json.load(open(STATE))
    pid = st.pop("switch_pid", None)
    if pid:
        try:
            os.kill(pid, signal.SIGTERM)
            time.sleep(1)
        except ProcessLookupError:
            pass
    json.dump(st, open(STATE, "w"))


def cmd_capture_start(a):
    st = json.load(open(STATE))
    d = os.path.join(a.out, a.tag)
    os.makedirs(d, exist_ok=True)
    pids = []
    for iface in ("t0", "t1"):
        for direction, name in (("out", "in"), ("in", "out")):
            # -Q out on t0/t1: frames sent into the switch (its ingress)
            path = os.path.join(d, f"s1_{iface}_{name}.pcap")
            p = subprocess.Popen(["tcpdump", "-i", iface, "-Q", direction, "-B", "65536", "-s", "256",
                                  "-U", "-w", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            pids.append(p.pid)
    st["tcpdump"], st["capture"] = pids, d
    json.dump(st, open(STATE, "w"))
    time.sleep(1.5)


def cmd_capture_stop(a):
    st = json.load(open(STATE))
    time.sleep(1.5)
    for pid in st.pop("tcpdump", []):
        try:
            os.kill(pid, signal.SIGINT)
        except ProcessLookupError:
            pass
    time.sleep(1)
    if VARIANTS[st["variant"]]["v2"]:
        with open(os.path.join(st["capture"], "events.json"), "w") as fh:
            json.dump(p4sec.read_events(), fh)
    json.dump(st, open(STATE, "w"))


def cmd_analyze(a):
    from common_pcap_analysis import analyze_paths, class_all
    rows = []
    for tag in sorted(os.listdir(a.out)):
        d = os.path.join(a.out, tag)
        if not os.path.isdir(d) or not tag.count("__") == 2:
            continue
        variant, workload, rate = tag.split("__")
        ins = [Path(d) / f"s1_{i}_in.pcap" for i in ("t0", "t1")]
        outs = [Path(d) / f"s1_{i}_out.pcap" for i in ("t0", "t1")]
        res = analyze_paths(ins, outs, 4840)
        sent = json.load(open(os.path.join(d, "tcpreplay.json"))) if os.path.exists(
            os.path.join(d, "tcpreplay.json")) else {}
        events = json.load(open(os.path.join(d, "events.json"))) if os.path.exists(
            os.path.join(d, "events.json")) else {}
        for cls in ("opcua_opn_cert", "opcua_other", class_all(4840)):
            r = res[cls]
            rows.append({"variant": variant, "workload": workload, "offered_pps": int(rate),
                         "achieved_pps": sent.get("pps", ""), "traffic_class": cls,
                         "ingress": int(r["ingress_packets"]), "delivered": int(r["matched_packets"]),
                         "delivered_pct": round(100 * r["matched_packets"] / r["ingress_packets"], 3)
                         if r["ingress_packets"] else "",
                         "latency_median_ms": round(r["latency_median_ms"], 4),
                         "latency_p99_ms": round(r["latency_p99_ms"], 4),
                         "latency_mean_ms": round(r["latency_mean_ms"], 4),
                         "events": " ".join(f"{k}={v}" for k, v in sorted(events.items()))})
    with open(os.path.join(a.out, "throughput.csv"), "w", newline="") as fh:
        wr = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
        wr.writeheader()
        wr.writerows(rows)
    for r in rows:
        if r["traffic_class"].startswith("opcua_all"):
            print(f"{r['variant']:16} {r['workload']:6} {r['offered_pps']:6} pps: delivered {r['delivered_pct']}% "
                  f"median {r['latency_median_ms']} ms p99 {r['latency_p99_ms']} ms")


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("cmd")
    ap.add_argument("arg", nargs="?")
    ap.add_argument("--repo", default="/repo")
    ap.add_argument("--out", default="/out")
    ap.add_argument("--connections", type=int, default=1000)
    ap.add_argument("--msg-pairs", type=int, default=10)
    ap.add_argument("--interleave", type=int, default=128)
    a = ap.parse_args()
    if a.cmd == "start":
        a.variant = a.arg
    if a.cmd == "capture-start":
        a.tag = a.arg
    {"prepare": cmd_prepare, "start": cmd_start, "reset": cmd_reset, "stop": cmd_stop,
     "capture-start": cmd_capture_start, "capture-stop": cmd_capture_stop, "analyze": cmd_analyze}[a.cmd](a)


if __name__ == "__main__":
    main()

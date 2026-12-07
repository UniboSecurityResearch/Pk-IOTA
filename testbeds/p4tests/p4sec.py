#!/usr/bin/env python3
"""P1: packet-level security tests of the Pk-IOTA P4 data planes on bmv2.

Runs inside the kathara/p4 image (p4c, simple_switch, scapy), started by
run_p4_security_tests.sh. For every variant it compiles the program, starts
simple_switch between two veth pairs (port 1 = client side t0, port 2 =
server side t1), and plays each case: crafted TCP/OPC UA frames are sent on
t0/t1 and the egress interfaces are captured. The body of every OPN carries
a marker: if the marker leaves the switch, the part of the OPN after the
ReceiverCertificateThumbprint (the encrypted nonce, in a real handshake) was
forwarded.

Verdicts: fwd (all markers of the case seen on egress), blocked (none),
partial (some). Each case states the verdict of a secure enforcement and the
verdict expected from each variant; for opcua_extraction.p4 (extraction, v1)
the expected verdict is its known behaviour, so a "pass" on a bypass case
means the bypass was reproduced.
"""
import argparse
import csv
import hashlib
import os
import random
import re
import struct
import subprocess
import sys
import time
from dataclasses import dataclass, field
from typing import Callable

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(1, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from scapy.all import IP, TCP, AsyncSniffer, Ether, conf  # noqa: E402

import opcua_wire as w  # noqa: E402
from pkiota_table_commands import LADDER_MAX, block_entries  # noqa: E402

THRIFT_PORT = 9090
FLOW_REGISTERS = ["flow_src", "flow_dst", "flow_ports", "flow_state", "flow_flags", "flow_next",
                  "flow_thumb_seq", "flow_thumb_have", "flow_thumb_part", "flow_ts", "src_slots",
                  "sweep_ptr"]
FLOW_SLOTS_TOTAL = 2 * 16384      # FLOW_SLOTS of pkiota_v2_core.p4, two ways
BLOCK_REGISTERS = ["flow_cert_id", "flow_cert_seq", "flow_cert_len", "flow_cert_next"]
EVENT_NAMES = {
    0: "OPN_ALLOWED", 1: "OPN_DENIED", 2: "OPN_PENDING", 3: "MALFORMED", 4: "FRAGMENT",
    5: "L3_UNSUPPORTED", 6: "FLOW_DENIED", 7: "OUT_OF_WINDOW", 8: "CTRL_INCOMPLETE",
    9: "CERT_TOO_LARGE", 10: "NONE_ALLOWED", 11: "NONE_DROP", 12: "SIGN_ALLOWED", 13: "SIGN_DROP",
    14: "SENDER_DENIED", 15: "SENDER_INCOMPLETE", 16: "UNTRACKED", 17: "FLOW_TABLE_FULL",
    18: "RESUBMIT_LIMIT", 19: "UNEXPECTED_MSG", 20: "SRC_GUARD", 21: "SYN_WITH_DATA",
    22: "RESUBMIT", 23: "NON_OPCUA", 24: "THUMB_LEN_INVALID", 25: "PENDING_UNTRACKED",
    26: "SENDER_MISMATCH", 27: "SRC_QUOTA",
}

VARIANTS = {
    "extraction": {"src": "testbeds/1client_1server/s1/opcua_extraction.p4", "v2": False, "sender": False,
                   "blocks": False},
    "extraction_v2": {"src": "testbeds/p4src/extraction_v2.p4", "v2": True, "sender": False, "blocks": False},
    "sender_check": {"src": "testbeds/p4src/sender_check.p4", "v2": True, "sender": True, "blocks": False},
    "sender_check_v2": {"src": "testbeds/p4src/sender_check_v2.p4", "v2": True, "sender": False, "blocks": True},
}

CLI_ENDPOINT = w.Endpoint("00:00:00:00:00:01", "10.0.0.1", "fd00::1", 40000, "t0")
SRV_ENDPOINT = w.Endpoint("00:00:00:00:00:02", "10.0.0.2", "fd00::2", 4840, "t1")


def run(cmd, check=True, **kw):
    res = subprocess.run(cmd, shell=isinstance(cmd, str), capture_output=True, text=True, **kw)
    if check and res.returncode != 0:
        raise RuntimeError(f"{cmd!r} failed ({res.returncode}): {res.stdout}\n{res.stderr}")
    return res


# --------------------------------------------------------------------------
# Switch
# --------------------------------------------------------------------------

def setup_links():
    for a, b in (("t0", "s0"), ("t1", "s1")):
        run(f"ip link del {a}", check=False)
        run(f"ip link add {a} type veth peer name {b}")
        for x in (a, b):
            run(f"ip link set {x} mtu 9500")
            run(f"ip link set {x} up")
            # no offloads: every frame reaches bmv2 exactly as scapy sent it
            run(f"ethtool -K {x} rx off tx off tso off gso off gro off lro off", check=False)


class Switch:
    def __init__(self, json_path, log_path, debug_log):
        self.json_path, self.log_path, self.debug_log = json_path, log_path, debug_log
        self.proc = None

    def start(self):
        cmd = ["simple_switch", "-i", "1@s0", "-i", "2@s1", "--thrift-port", str(THRIFT_PORT)]
        if self.debug_log:
            cmd += ["--log-file", self.log_path, "--log-flush", "--log-level", "debug"]
        cmd.append(self.json_path)
        self.proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=open(self.log_path + ".stderr", "w"))
        for _ in range(60):
            if self.proc.poll() is not None:
                raise RuntimeError(f"simple_switch exited, see {self.log_path}.stderr")
            if run(["simple_switch_CLI", "--thrift-port", str(THRIFT_PORT)], check=False,
                   input="help\n").returncode == 0:
                return
            time.sleep(0.5)
        raise RuntimeError("simple_switch did not start")

    def stop(self):
        if self.proc and self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(10)
            except subprocess.TimeoutExpired:
                self.proc.kill()

    @staticmethod
    def cli(cmds):
        out = run(["simple_switch_CLI", "--thrift-port", str(THRIFT_PORT)], input="\n".join(cmds) + "\n").stdout
        bad = [line for line in out.splitlines() if re.search(r"\bError\b|Invalid|not found|exception", line, re.I)]
        if bad:
            raise RuntimeError("simple_switch_CLI: " + " | ".join(bad) + "\n" + "\n".join(cmds))
        return out


# --------------------------------------------------------------------------
# Certificates and table contents
# --------------------------------------------------------------------------

def gen_cert(workdir, name, bits, san=None):
    der = os.path.join(workdir, f"{name}.der")
    if not os.path.exists(der):
        cmd = ["openssl", "req", "-x509", "-newkey", f"rsa:{bits}", "-nodes", "-keyout",
               os.path.join(workdir, f"{name}.key"), "-outform", "DER", "-out", der,
               "-subj", f"/CN=pkiota-{name}", "-days", "2"]
        if san:
            cmd += ["-addext", "subjectAltName=" + san]
        run(cmd)
    return open(der, "rb").read()


def thumb(der):
    return hashlib.sha1(der).digest()


def ladder_keys(der):
    """sender_cert_table key of a DER certificate: length (16 bit), seven
    256-byte chunks, then the remainder split in 128/64/32/16/8/4/2/1 bytes
    (descending powers of two, in this order); absent chunks are 0."""
    n = len(der)
    if n > 2047:
        raise ValueError("certificate larger than the sender_check ladder (2047 bytes)")
    keys, off = [n], 0
    for i in range(7):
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


@dataclass
class Material:
    server: bytes
    client: bytes
    rogue: bytes
    client4096: bytes
    oversize: bytes
    large: bytes = b""      # trusted, above the 2047-byte sender_check ladder

    @property
    def allowed(self):
        return [c for c in (self.server, self.client, self.client4096, self.large) if c]


def trust_cmds(variant, mat, keep=None):
    """Tables that make the certificates of keep (default: all allowed)
    trusted. Certificate ids of sender_check_v2 follow mat.allowed, so that
    removing one keeps the ids of the others."""
    keep = mat.allowed if keep is None else keep
    cmds = ["table_clear thumbprint_table"]
    cmds += [f"table_add thumbprint_table NoAction 0x{thumb(c).hex()} =>" for c in keep]
    if VARIANTS[variant]["sender"]:
        cmds.append("table_clear sender_cert_table")
        for c in keep:
            if len(c) <= LADDER_MAX:   # larger ones are not installable (the controller skips them)
                cmds.append("table_add sender_cert_table NoAction " +
                            " ".join(hex(k) for k in ladder_keys(c)) + " =>")
    if VARIANTS[variant]["blocks"]:
        cmds += ["table_clear trusted_serial", "table_clear cert_block"]
        for i, c in enumerate(mat.allowed):
            if any(c is k for k in keep):
                cmds += block_entries(c, i + 1)
    return cmds


def baseline_cmds(variant, mat):
    cmds = trust_cmds(variant, mat)
    if VARIANTS[variant]["v2"]:
        cmds += ["table_set_default pkiota_policy set_policy 1 0",
                 "table_set_default pkiota_flow_policy set_flow_policy 0",
                 "table_set_default pkiota_flow_limits set_flow_limits 1024",
                 "table_clear legacy_src", "table_clear legacy_dst",
                 "table_clear src_guard", "table_set_default src_guard guard_pass",
                 "counter_reset pkiota_events"]
        cmds += [f"register_reset {r}" for r in FLOW_REGISTERS]
    if VARIANTS[variant]["blocks"]:
        cmds += [f"register_reset {r}" for r in BLOCK_REGISTERS]
    return cmds


def read_events():
    out = Switch.cli([f"counter_read pkiota_events {i}" for i in EVENT_NAMES])
    counts = {}
    # "pkiota_events[3]= (120 bytes, 2 packets)" (older bmv2: BmCounterValue(bytes=.., packets=..))
    for idx, p1, p2 in re.findall(r"pkiota_events\[(\d+)\]\s*=\s*\S*\(?[^)]*?(?:packets=(\d+)|(\d+) packets)", out):
        pkts = int(p1 or p2)
        if pkts:
            counts[EVENT_NAMES[int(idx)]] = pkts
    return counts


# --------------------------------------------------------------------------
# Cases
# --------------------------------------------------------------------------

@dataclass
class Ctx:
    mat: Material
    port: int
    variant: str

    def flow(self, **kw):
        kw.setdefault("cport", self.port)
        return w.TcpFlow(CLI_ENDPOINT, SRV_ENDPOINT, **kw)


@dataclass
class Case:
    name: str
    desc: str
    build: Callable
    secure: str
    expect: dict            # variant -> expected verdict
    setup: Callable = None  # variant -> extra CLI commands
    note: str = ""


def mk(name):
    return b"<SECRET-" + name.encode() + b">"


def prelude(f):
    """TCP handshake + HEL/ACK, as an OPC UA client and server do."""
    return f.handshake() + f.cdata(w.hel()) + f.sdata(w.ack())


def send(frames):
    return [("send", i, p) for i, p in frames]


def c_opn(ctx, name, sender=None, receiver=None, **kw):
    sender = ctx.mat.client if sender is None else sender
    receiver = thumb(ctx.mat.server) if receiver is None else receiver
    return w.opn(sender, receiver, mk(name), **kw)[0]


def E(v1, v2, sc, sc2=None):
    """Expected verdicts; sender_check_v2 defaults to the secure one."""
    e = {"extraction": v1, "extraction_v2": v2, "sender_check": sc}
    if sc2 is not None:
        e["sender_check_v2"] = sc2
    return e


def case_list():
    cases = []

    def add(name, desc, secure, expect, note="", setup=None):
        expect = {"sender_check_v2": secure, **expect}

        def deco(fn):
            cases.append(Case(name, desc, fn, secure, expect, setup, note))
            return fn
        return deco

    @add("allowed_opn", "OPN to a trusted server certificate, one segment", "fwd", E("fwd", "fwd", "fwd"))
    def _(ctx):
        f = ctx.flow()
        return send(prelude(f) + f.cdata(c_opn(ctx, "allowed_opn"))), [(mk("allowed_opn"), "t1")]

    @add("denied_opn", "OPN to an untrusted (rogue) certificate", "blocked", E("blocked", "blocked", "blocked"))
    def _(ctx):
        f = ctx.flow()
        return send(prelude(f) + f.cdata(c_opn(ctx, "denied_opn", receiver=thumb(ctx.mat.rogue)))), \
            [(mk("denied_opn"), "t1")]

    @add("port_not_4840", "rogue server on TCP 4841, untrusted thumbprint", "blocked",
         E("fwd", "blocked", "blocked"), "v1 parses OPC UA only on port 4840")
    def _(ctx):
        f = ctx.flow(sport=4841)
        return send(prelude(f) + f.cdata(c_opn(ctx, "port_not_4840", receiver=thumb(ctx.mat.rogue)))), \
            [(mk("port_not_4840"), "t1")]

    @add("split_mss536_allowed", "trusted OPN split in 536-byte segments", "fwd",
         E("fwd", "fwd", "blocked"), "sender_check: certificate not in one segment (limitation)")
    def _(ctx):
        f = ctx.flow()
        return send(prelude(f) + f.cdata(c_opn(ctx, "split_mss536_allowed"), mss=536)), \
            [(mk("split_mss536_allowed"), "t1")]

    @add("split_mss536_denied", "untrusted OPN split in 536-byte segments (small MSS)", "blocked",
         E("fwd", "blocked", "blocked"), "v1: parser error -> forwarded unchecked")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "split_mss536_denied", receiver=thumb(ctx.mat.rogue))
        return send(prelude(f) + f.cdata(msg, mss=536)), [(mk("split_mss536_denied"), "t1")]

    @add("split_4096_mtu1500_allowed", "4096-bit client certificate, 1448-byte segments, trusted", "fwd",
         E("fwd", "fwd", "blocked"), "sender_check: certificate not in one segment (limitation)")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "split_4096_mtu1500_allowed", sender=ctx.mat.client4096)
        return send(prelude(f) + f.cdata(msg, mss=1448)), [(mk("split_4096_mtu1500_allowed"), "t1")]

    @add("split_4096_mtu1500_denied", "4096-bit client certificate, 1448-byte segments, untrusted", "blocked",
         E("fwd", "blocked", "blocked"), "v1: thumbprint in the second segment -> forwarded unchecked")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "split_4096_mtu1500_denied", sender=ctx.mat.client4096, receiver=thumb(ctx.mat.rogue))
        return send(prelude(f) + f.cdata(msg, mss=1448)), [(mk("split_4096_mtu1500_denied"), "t1")]

    @add("denied_body_spill", "untrusted OPN, thumbprint in segment 1, body continues in segment 2", "blocked",
         E("fwd", "blocked", "blocked"), "v1 drops only the segment with the thumbprint")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "denied_body_spill", receiver=thumb(ctx.mat.rogue))
        cut = w.thumb_field_offset(ctx.mat.client) + 24 + 8
        return send(prelude(f) + f.cdata(msg, cuts=[cut])), [(mk("denied_body_spill"), "t1")]

    @add("thumb_straddle_allowed", "trusted OPN, thumbprint ByteString split across two segments", "fwd",
         E("fwd", "fwd", "fwd"))
    def _(ctx):
        f = ctx.flow()
        cut = w.thumb_field_offset(ctx.mat.client) + 10
        return send(prelude(f) + f.cdata(c_opn(ctx, "thumb_straddle_allowed"), cuts=[cut])), \
            [(mk("thumb_straddle_allowed"), "t1")]

    @add("thumb_straddle_denied", "untrusted OPN, thumbprint ByteString split across two segments", "blocked",
         E("fwd", "blocked", "blocked"))
    def _(ctx):
        f = ctx.flow()
        cut = w.thumb_field_offset(ctx.mat.client) + 10
        msg = c_opn(ctx, "thumb_straddle_denied", receiver=thumb(ctx.mat.rogue))
        return send(prelude(f) + f.cdata(msg, cuts=[cut])), [(mk("thumb_straddle_denied"), "t1")]

    def ooo(ctx, name, receiver):
        f = ctx.flow()
        msg = c_opn(ctx, name, receiver=receiver)
        t = w.thumb_field_offset(ctx.mat.client)
        steps = send(prelude(f))
        segs = f.cdata(msg, cuts=[t, 300])
        # segment 3 (body) before segment 2 (thumbprint), then retransmitted
        steps += send([segs[0], segs[2], segs[1], segs[2]])
        return steps, [(mk(name), "t1")]

    @add("out_of_order_allowed", "trusted OPN, body segment before the thumbprint segment, retransmitted",
         "fwd", E("fwd", "fwd", "fwd"))
    def _(ctx):
        return ooo(ctx, "out_of_order_allowed", thumb(ctx.mat.server))

    @add("out_of_order_denied", "untrusted OPN, body segment before the thumbprint segment, retransmitted",
         "blocked", E("fwd", "blocked", "blocked"))
    def _(ctx):
        return ooo(ctx, "out_of_order_denied", thumb(ctx.mat.rogue))

    @add("ipv4_options", "untrusted OPN in IPv4 packets with options (Router Alert)", "blocked",
         E("fwd", "blocked", "blocked"), "v1 ignores IHL")
    def _(ctx):
        f = ctx.flow(ip_options=w.ROUTER_ALERT)
        return send(prelude(f) + f.cdata(c_opn(ctx, "ipv4_options", receiver=thumb(ctx.mat.rogue)))), \
            [(mk("ipv4_options"), "t1")]

    @add("ipv4_options_allowed", "trusted OPN in IPv4 packets with options", "fwd", E("fwd", "fwd", "fwd"),
         "v1 misparses the TCP header and forwards without checking")
    def _(ctx):
        f = ctx.flow(ip_options=w.ROUTER_ALERT)
        return send(prelude(f) + f.cdata(c_opn(ctx, "ipv4_options_allowed"))), [(mk("ipv4_options_allowed"), "t1")]

    @add("ipv4_fragments", "untrusted OPN sent as IPv4 fragments", "blocked", E("fwd", "blocked", "blocked"))
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "ipv4_fragments", receiver=thumb(ctx.mat.rogue))
        return send(prelude(f) + w.fragments(f.cdata(msg), 512)), [(mk("ipv4_fragments"), "t1")]

    @add("vlan_8021q", "untrusted OPN in 802.1Q-tagged frames", "blocked", E("fwd", "blocked", "blocked"))
    def _(ctx):
        f = ctx.flow(vlan=10)
        return send(prelude(f) + f.cdata(c_opn(ctx, "vlan_8021q", receiver=thumb(ctx.mat.rogue)))), \
            [(mk("vlan_8021q"), "t1")]

    @add("ipv6_denied", "untrusted OPN over IPv6", "blocked", E("fwd", "blocked", "blocked"))
    def _(ctx):
        f = ctx.flow(ipver=6)
        return send(prelude(f) + f.cdata(c_opn(ctx, "ipv6_denied", receiver=thumb(ctx.mat.rogue)))), \
            [(mk("ipv6_denied"), "t1")]

    @add("ipv6_allowed", "trusted OPN over IPv6", "fwd", E("fwd", "fwd", "fwd"))
    def _(ctx):
        f = ctx.flow(ipver=6)
        return send(prelude(f) + f.cdata(c_opn(ctx, "ipv6_allowed"))), [(mk("ipv6_allowed"), "t1")]

    @add("policy_uri_300", "untrusted OPN with a 300-byte SecurityPolicyUri", "blocked",
         E("fwd", "blocked", "blocked"), "v1: varbit<2048> overflow -> parser error -> forwarded")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "policy_uri_300", receiver=thumb(ctx.mat.rogue), policy=b"x" * 300)
        return send(prelude(f) + f.cdata(msg)), [(mk("policy_uri_300"), "t1")]

    @add("thumb_len_32", "thumbprint ByteString of length 32 starting with a trusted thumbprint", "blocked",
         E("fwd", "blocked", "blocked"), "v1 does not check the length")
    def _(ctx):
        f = ctx.flow()
        field_ = struct.pack("<i", 32) + thumb(ctx.mat.server) + bytes(12)
        msg = c_opn(ctx, "thumb_len_32", thumb_field=field_)
        return send(prelude(f) + f.cdata(msg)), [(mk("thumb_len_32"), "t1")]

    @add("sign_mode_default", "Sign mode (null thumbprint) followed by trusted-thumbprint bytes, default policy",
         "blocked", E("fwd", "blocked", "blocked"), "v1 reads the 20 bytes after the null length")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "sign_mode_default", thumb_field=struct.pack("<i", -1) + thumb(ctx.mat.server))
        return send(prelude(f) + f.cdata(msg)), [(mk("sign_mode_default"), "t1")]

    @add("sign_mode_allowed", "Sign mode with pkiota_policy allow_sign=1", "fwd", E("fwd", "fwd", "fwd"),
         setup=lambda v: ["table_set_default pkiota_policy set_policy 1 1"] if VARIANTS[v]["v2"] else [])
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "sign_mode_allowed", thumb_field=struct.pack("<i", -1) + thumb(ctx.mat.server))
        return send(prelude(f) + f.cdata(msg)), [(mk("sign_mode_allowed"), "t1")]

    @add("len16_overflow", "untrusted OPN in a 8195-byte segment (16-bit length overflow in v1)", "blocked",
         E("fwd", "blocked", "blocked"))
    def _(ctx):
        f = ctx.flow()
        sec_len = len(w.opn_security_header(ctx.mat.client, thumb(ctx.mat.rogue)))
        msg = c_opn(ctx, "len16_overflow", receiver=thumb(ctx.mat.rogue), body_len=8195 - 8 - sec_len)
        assert len(msg) == 8195
        return send(prelude(f) + f.cdata(msg)), [(mk("len16_overflow"), "t1")]

    @add("hel_opn_coalesced_denied", "HEL and untrusted OPN in the same segment", "blocked",
         E("fwd", "blocked", "blocked"))
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "hel_opn_coalesced_denied", receiver=thumb(ctx.mat.rogue))
        return send(f.handshake() + f.cdata(w.hel() + msg)), [(mk("hel_opn_coalesced_denied"), "t1")]

    @add("hel_opn_coalesced_allowed", "HEL and trusted OPN in the same segment", "fwd",
         E("fwd", "blocked", "blocked", "blocked"),
         "v2: a control message must be alone in its segment (fail-closed)")
    def _(ctx):
        f = ctx.flow()
        return send(f.handshake() + f.cdata(w.hel() + c_opn(ctx, "hel_opn_coalesced_allowed"))), \
            [(mk("hel_opn_coalesced_allowed"), "t1")]

    def partial_ack(ctx, name, receiver):
        f = ctx.flow()
        h = w.hel()
        steps = send(f.handshake())
        hel_seq = f.cnext
        steps += send(f.cdata(h) + f.sdata(w.ack()))
        msg = c_opn(ctx, name, receiver=receiver)
        # retransmission from the middle of HEL, collapsed with the OPN
        half = len(h) // 2
        steps += send(f.cdata(h[half:] + msg, seq=hel_seq + half, advance=False))
        return steps, [(mk(name), "t1")]

    @add("partial_ack_retx_denied", "retransmission: tail of HEL + untrusted OPN in one segment", "blocked",
         E("fwd", "blocked", "blocked"), "v2 parses the OPN at the tracked boundary (resubmit)")
    def _(ctx):
        return partial_ack(ctx, "partial_ack_retx_denied", thumb(ctx.mat.rogue))

    @add("partial_ack_retx_allowed", "retransmission: tail of HEL + trusted OPN in one segment", "fwd",
         E("fwd", "fwd", "fwd"))
    def _(ctx):
        return partial_ack(ctx, "partial_ack_retx_allowed", thumb(ctx.mat.server))

    @add("none_policy_allowed", "SecurityPolicy None OPN, default policy allow_none=1", "fwd",
         E("fwd", "fwd", "fwd"))
    def _(ctx):
        f = ctx.flow()
        msg = w.opn(None, None, mk("none_policy_allowed"), policy=w.POLICY_NONE)[0]
        return send(prelude(f) + f.cdata(msg)), [(mk("none_policy_allowed"), "t1")]

    @add("none_policy_denied", "SecurityPolicy None OPN with allow_none=0", "blocked",
         E("fwd", "blocked", "blocked"), "v1 has no knob",
         setup=lambda v: ["table_set_default pkiota_policy set_policy 0 0"] if VARIANTS[v]["v2"] else [])
    def _(ctx):
        f = ctx.flow()
        msg = w.opn(None, None, mk("none_policy_denied"), policy=w.POLICY_NONE)[0]
        return send(prelude(f) + f.cdata(msg)), [(mk("none_policy_denied"), "t1")]

    def v2_only(cmds):
        return lambda v: cmds if VARIANTS[v]["v2"] else []

    legacy_key = "0x00000000000000000000ffff" + "".join(f"{int(x):02x}" for x in SRV_ENDPOINT.ip4.split("."))

    @add("none_policy_legacy_endpoint", "SecurityPolicy None OPN with allow_none=0, the server listed in "
         "legacy_dst with allow_none=1", "fwd", E("fwd", "fwd", "fwd"),
         "per-endpoint exception for a legacy device",
         setup=v2_only(["table_set_default pkiota_policy set_policy 0 0",
                        f"table_add legacy_src set_legacy {legacy_key} => 1 0",
                        f"table_add legacy_dst set_legacy {legacy_key} => 1 0"]))
    def _(ctx):
        f = ctx.flow()
        msg = w.opn(None, None, mk("none_policy_legacy_endpoint"), policy=w.POLICY_NONE)[0]
        return send(prelude(f) + f.cdata(msg)), [(mk("none_policy_legacy_endpoint"), "t1")]

    @add("none_policy_other_legacy", "SecurityPolicy None OPN with allow_none=0, another address "
         "(10.0.0.9) listed as legacy", "blocked", E("fwd", "blocked", "blocked"), "v1 has no knob",
         setup=v2_only(["table_set_default pkiota_policy set_policy 0 0",
                        "table_add legacy_src set_legacy 0x00000000000000000000ffff0a000009 => 1 0",
                        "table_add legacy_dst set_legacy 0x00000000000000000000ffff0a000009 => 1 0"]))
    def _(ctx):
        f = ctx.flow()
        msg = w.opn(None, None, mk("none_policy_other_legacy"), policy=w.POLICY_NONE)[0]
        return send(prelude(f) + f.cdata(msg)), [(mk("none_policy_other_legacy"), "t1")]

    def fin(f):
        return [(f.cli.iface, f._frame(True, f._tcp(True, "FA", f.cnext, f.snext)))]

    @add("src_quota_exceeded", "source quota 3: three half-open connections of the client, then a "
         "trusted OPN on a fourth one", "blocked", E("fwd", "blocked", "blocked"),
         "flow-table exhaustion: the fourth SYN is dropped (v1 keeps no state)",
         setup=v2_only(["table_set_default pkiota_flow_limits set_flow_limits 3"]))
    def _(ctx):
        steps = []
        for i in range(1, 4):
            steps += send(ctx.flow(cport=ctx.port + 1000 + i).syn())
        f = ctx.flow()
        return steps + send(prelude(f) + f.cdata(c_opn(ctx, "src_quota_exceeded"))), \
            [(mk("src_quota_exceeded"), "t1")]

    @add("src_quota_closed_released", "source quota 2: a connection of the client closed with FIN, one "
         "half-open, then a trusted OPN on a third one", "fwd", E("fwd", "fwd", "fwd"),
         "a closed slot no longer counts for its source",
         setup=v2_only(["table_set_default pkiota_flow_limits set_flow_limits 2"]))
    def _(ctx):
        a = ctx.flow(cport=ctx.port + 1001)
        steps = send(a.handshake() + fin(a))
        steps += send(ctx.flow(cport=ctx.port + 1002).syn())
        f = ctx.flow()
        return steps + send(prelude(f) + f.cdata(c_opn(ctx, "src_quota_closed_released"))), \
            [(mk("src_quota_closed_released"), "t1")]

    quota2 = v2_only(["table_set_default pkiota_flow_limits set_flow_limits 2"])

    def srv_flags(f, flags):
        """A segment of the server without payload (RST, FIN)."""
        return [(f.srv.iface, f._frame(False, f._tcp(False, flags, f.snext, f.cnext)))]

    def wait(ctx, secs):
        """Let slots expire (only the stateful data planes need it)."""
        return [("sleep", secs)] if VARIANTS[ctx.variant]["v2"] else []

    def sweep(ctx):
        return [("sweep",)] if VARIANTS[ctx.variant]["v2"] else []

    @add("src_quota_peer_rst_released", "source quota 2: two connections of the client refused by the "
         "server with RST (closed port), then a trusted OPN on a third one", "fwd", E("fwd", "fwd", "fwd"),
         "a RST also releases the other direction of the connection", setup=quota2)
    def _(ctx):
        steps = []
        for i in (1, 2):
            g = ctx.flow(cport=ctx.port + 1000 + i)
            steps += send(g.syn() + srv_flags(g, "RA"))
        f = ctx.flow()
        return steps + send(prelude(f) + f.cdata(c_opn(ctx, "src_quota_peer_rst_released"))), \
            [(mk("src_quota_peer_rst_released"), "t1")]

    @add("src_quota_aborted_by_server", "source quota 2: two established connections of the client aborted "
         "by the server with RST, then a trusted OPN on a third one", "fwd", E("fwd", "fwd", "fwd"),
         "a RST also releases the other direction of the connection", setup=quota2)
    def _(ctx):
        steps = []
        for i in (1, 2):
            g = ctx.flow(cport=ctx.port + 1000 + i)
            steps += send(prelude(g) + srv_flags(g, "RA"))
        f = ctx.flow()
        return steps + send(prelude(f) + f.cdata(c_opn(ctx, "src_quota_aborted_by_server"))), \
            [(mk("src_quota_aborted_by_server"), "t1")]

    @add("src_quota_fin_with_data_released", "source quota 2: a connection whose client sends its last "
         "data with FIN, one half-open, then a trusted OPN on a third one", "fwd", E("fwd", "fwd", "fwd"),
         "a FIN that carries data also closes the direction", setup=quota2)
    def _(ctx):
        a = ctx.flow(cport=ctx.port + 1001)
        hel_fin = [(a.cli.iface, a._frame(True, a._tcp(True, "FPA", a.cnext, a.snext, w.hel())))]
        steps = send(a.handshake() + hel_fin)
        steps += send(ctx.flow(cport=ctx.port + 1002).syn())
        f = ctx.flow()
        return steps + send(prelude(f) + f.cdata(c_opn(ctx, "src_quota_fin_with_data_released"))), \
            [(mk("src_quota_fin_with_data_released"), "t1")]

    @add("src_quota_embryo_expired", "source quota 2: two SYNs of the client never answered, then, after "
         "10 s, a trusted OPN on a third one", "fwd", E("fwd", "fwd", "fwd"),
         "half-open directions stop counting once expired (sweep of the flow table)", setup=quota2)
    def _(ctx):
        steps = []
        for i in (1, 2):
            steps += send(ctx.flow(cport=ctx.port + 1000 + i).syn())
        steps += wait(ctx, 11) + sweep(ctx)
        f = ctx.flow()
        return steps + send(prelude(f) + f.cdata(c_opn(ctx, "src_quota_embryo_expired"))), \
            [(mk("src_quota_embryo_expired"), "t1")]

    @add("src_quota_closed_by_server", "source quota 2: two connections closed by the server with FIN and "
         "left half-closed by the client, then, after 60 s, a trusted OPN on a third one", "fwd",
         E("fwd", "fwd", "fwd"),
         "a direction whose peer sent FIN expires after 60 s idle (close_wait of conntrack)", setup=quota2)
    def _(ctx):
        steps = []
        for i in (1, 2):
            g = ctx.flow(cport=ctx.port + 1000 + i)
            steps += send(prelude(g) + srv_flags(g, "FA"))
        steps += wait(ctx, 61) + sweep(ctx)
        f = ctx.flow()
        return steps + send(prelude(f) + f.cdata(c_opn(ctx, "src_quota_closed_by_server"))), \
            [(mk("src_quota_closed_by_server"), "t1")]

    @add("src_quota_expired_retaken", "source quota 2: two SYNs never answered expire, two more SYNs reach "
         "the quota, then a trusted OPN on one of the expired connections", "blocked",
         E("fwd", "blocked", "blocked"),
         "an expired slot counts again when its direction resumes, within the quota", setup=quota2)
    def _(ctx):
        a = ctx.flow(cport=ctx.port + 1001)
        b = ctx.flow(cport=ctx.port + 1002)
        steps = send(a.syn() + b.syn()) + wait(ctx, 11) + sweep(ctx)
        steps += send(ctx.flow(cport=ctx.port + 1003).syn() + ctx.flow(cport=ctx.port + 1004).syn())
        steps += send(a.synack() + a.cdata(w.hel()) + a.sdata(w.ack()) +
                      a.cdata(c_opn(ctx, "src_quota_expired_retaken")))
        return steps, [(mk("src_quota_expired_retaken"), "t1")]

    strict_guard = v2_only([
        f"table_add src_guard guard_pass 1 0x00000000000000000000ffff{''.join(f'{int(x):02x}' for x in CLI_ENDPOINT.ip4.split('.'))}/128 =>",
        f"table_add src_guard guard_pass 2 0x00000000000000000000ffff{''.join(f'{int(x):02x}' for x in SRV_ENDPOINT.ip4.split('.'))}/128 =>",
        "table_set_default src_guard guard_drop"])

    @add("strict_guard_split_allowed", "strict src_guard, trusted OPN in 536-byte segments (resubmissions)",
         "fwd", E("fwd", "fwd", "blocked", "fwd"), "sender_check: certificate not in one segment (limitation)",
         setup=strict_guard)
    def _(ctx):
        f = ctx.flow()
        return send(prelude(f) + f.cdata(c_opn(ctx, "strict_guard_split_allowed"), mss=536)), \
            [(mk("strict_guard_split_allowed"), "t1")]

    @add("strict_guard_spoofed", "strict src_guard, trusted OPN from a spoofed client address", "blocked",
         E("fwd", "blocked", "blocked"), "v1 has no guard", setup=strict_guard)
    def _(ctx):
        spoof = w.Endpoint(CLI_ENDPOINT.mac, "10.0.0.66", "fd00::66", ctx.port, "t0")
        f = w.TcpFlow(spoof, SRV_ENDPOINT, cport=ctx.port)
        return send(prelude(f) + f.cdata(c_opn(ctx, "strict_guard_spoofed"))), [(mk("strict_guard_spoofed"), "t1")]

    @add("cert_len_huge", "SenderCertificate length field = 1,000,000", "blocked",
         E("blocked", "blocked", "blocked"))
    def _(ctx):
        f = ctx.flow()
        return send(prelude(f) + f.cdata(c_opn(ctx, "cert_len_huge", cert_len=1000000))), \
            [(mk("cert_len_huge"), "t1")]

    @add("sender_cert_2300B", "2300 random bytes as sender certificate, trusted receiver, one jumbo segment",
         "fwd", E("fwd", "fwd", "blocked", "blocked"),
         "sender_check ladder holds at most 2047 bytes (limitation); sender_check_v2: not a DER certificate")
    def _(ctx):
        f = ctx.flow()
        return send(prelude(f) + f.cdata(c_opn(ctx, "sender_cert_2300B", sender=ctx.mat.oversize))), \
            [(mk("sender_cert_2300B"), "t1")]

    @add("rogue_client", "OPN from an untrusted client certificate to the trusted server", "blocked",
         E("fwd", "fwd", "blocked"), "receiver-only check forwards it by design (No_Rogue_Client falsified)")
    def _(ctx):
        f = ctx.flow()
        return send(prelude(f) + f.cdata(c_opn(ctx, "rogue_client", sender=ctx.mat.rogue))), \
            [(mk("rogue_client"), "t1")]

    @add("rogue_client_response", "server OPN response addressed to the rogue client certificate", "blocked",
         E("blocked", "blocked", "blocked"))
    def _(ctx):
        f = ctx.flow()
        steps = send(prelude(f) + f.cdata(c_opn(ctx, "rogue_client_req", sender=ctx.mat.rogue)))
        resp = w.opn(ctx.mat.server, thumb(ctx.mat.rogue), mk("rogue_client_response"))[0]
        return steps + send(f.sdata(resp)), [(mk("rogue_client_response"), "t0")]

    @add("full_handshake_allowed", "trusted OPN request and response (both directions)", "fwd",
         E("fwd", "fwd", "fwd"))
    def _(ctx):
        f = ctx.flow()
        req = c_opn(ctx, "full_handshake_req")
        resp = w.opn(ctx.mat.server, thumb(ctx.mat.client), mk("full_handshake_resp"))[0]
        return send(prelude(f) + f.cdata(req) + f.sdata(resp)), \
            [(mk("full_handshake_req"), "t1"), (mk("full_handshake_resp"), "t0")]

    @add("renewal_after_removal", "OPN renewal on an established channel after the server thumbprint "
         "was removed", "blocked", E("blocked", "blocked", "blocked"))
    def _(ctx):
        f = ctx.flow()
        steps = send(prelude(f) + f.cdata(c_opn(ctx, "renewal_first")))
        keep = [c for c in ctx.mat.allowed if c is not ctx.mat.server]
        steps.append(("cli", ["table_clear thumbprint_table"] +
                      [f"table_add thumbprint_table NoAction 0x{thumb(c).hex()} =>" for c in keep]))
        steps += send(f.cdata(c_opn(ctx, "renewal_after_removal")))
        return steps, [(mk("renewal_after_removal"), "t1")]

    @add("syn_reset_after_deny", "spoofed SYN with the same 4-tuple after a denied OPN, then the body", "blocked",
         E("fwd", "blocked", "blocked"), "v2 does not reset a denied direction on SYN")
    def _(ctx):
        f = ctx.flow()
        steps = send(prelude(f))
        msg = c_opn(ctx, "syn_reset_after_deny", receiver=thumb(ctx.mat.rogue))
        cut = w.thumb_field_offset(ctx.mat.client) + 24 + 8
        segs = f.cdata(msg, cuts=[cut])
        g = ctx.flow()
        return steps + send([segs[0]] + g.syn() + [segs[1]]), [(mk("syn_reset_after_deny"), "t1")]

    @add("non_opcua_flow", "TCP flow whose first payload is not OPC UA (HTTP)", "fwd", E("fwd", "fwd", "fwd"))
    def _(ctx):
        f = ctx.flow(sport=8080)
        payload = b"GET / HTTP/1.1\r\nHost: x\r\n\r\n" + mk("non_opcua_flow")
        return send(f.handshake() + f.cdata(payload)), [(mk("non_opcua_flow"), "t1")]

    @add("arp", "ARP request (broadcast)", "fwd", E("fwd", "fwd", "fwd"))
    def _(ctx):
        return send(w.arp_request(CLI_ENDPOINT, SRV_ENDPOINT.ip4, mk("arp"))), [(mk("arp"), "t1")]

    @add("non_ip_ethertype", "non-IP frame (EtherType 0x88B5)", "fwd", E("fwd", "fwd", "fwd"))
    def _(ctx):
        return send(w.raw_ethertype(CLI_ENDPOINT, SRV_ENDPOINT, 0x88B5, mk("non_ip_ethertype"))), \
            [(mk("non_ip_ethertype"), "t1")]

    @add("untracked_strict", "trusted OPN on a flow whose SYN was not seen, default allow_untracked=0", "blocked",
         E("fwd", "blocked", "blocked"), "v2 default: payload of untracked flows is dropped")
    def _(ctx):
        f = ctx.flow()
        return send(f.cdata(w.hel()) + f.cdata(c_opn(ctx, "untracked_strict"))), [(mk("untracked_strict"), "t1")]

    untracked_ok = (lambda v: ["table_set_default pkiota_flow_policy set_flow_policy 1"]
                    if VARIANTS[v]["v2"] else [])

    @add("untracked_permissive_allowed", "untracked flow, allow_untracked=1, trusted OPN", "fwd",
         E("fwd", "fwd", "fwd"), setup=untracked_ok)
    def _(ctx):
        f = ctx.flow()
        return send(f.cdata(w.hel()) + f.cdata(c_opn(ctx, "untracked_permissive_allowed"))), \
            [(mk("untracked_permissive_allowed"), "t1")]

    @add("untracked_permissive_denied", "untracked flow, allow_untracked=1, untrusted OPN", "blocked",
         E("blocked", "blocked", "blocked"), setup=untracked_ok)
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "untracked_permissive_denied", receiver=thumb(ctx.mat.rogue))
        return send(f.cdata(w.hel()) + f.cdata(msg)), [(mk("untracked_permissive_denied"), "t1")]

    @add("untracked_permissive_split", "untracked flow, allow_untracked=1, trusted OPN split in 536-byte "
         "segments", "fwd", E("fwd", "fwd", "blocked"),
         "v2 starts tracking at the OPN; sender_check: certificate not in one segment", setup=untracked_ok)
    def _(ctx):
        f = ctx.flow()
        return send(f.cdata(w.hel()) + f.cdata(c_opn(ctx, "untracked_permissive_split"), mss=536)), \
            [(mk("untracked_permissive_split"), "t1")]

    @add("untracked_permissive_split_denied", "untracked flow, allow_untracked=1, untrusted OPN split in "
         "536-byte segments", "blocked", E("fwd", "blocked", "blocked"), setup=untracked_ok)
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "untracked_permissive_split_denied", receiver=thumb(ctx.mat.rogue))
        return send(f.cdata(w.hel()) + f.cdata(msg, mss=536)), [(mk("untracked_permissive_split_denied"), "t1")]

    # ---- sender certificate checks (sender_check, sender_check_v2) ----

    def tampered(ctx, at):
        """The trusted client certificate with byte at changed: same length
        and serialNumber, another public key or signature."""
        b = bytearray(ctx.mat.client)
        b[at] ^= 0x01
        return bytes(b)

    @add("sender_tampered", "trusted client certificate with one byte changed (same serial and length), "
         "one segment", "blocked", E("fwd", "fwd", "blocked", "blocked"),
         "receiver-only check does not inspect the sender")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "sender_tampered", sender=tampered(ctx, 400))
        return send(prelude(f) + f.cdata(msg)), [(mk("sender_tampered"), "t1")]

    @add("sender_tampered_split", "the same in 536-byte segments, changed byte in the second segment",
         "blocked", E("fwd", "fwd", "blocked", "blocked"), "sender_check: certificate not in one segment")
    def _(ctx):
        f = ctx.flow()
        # certificate from OPN offset 76: its byte 700 is in the second segment
        msg = c_opn(ctx, "sender_tampered_split", sender=tampered(ctx, 700))
        return send(prelude(f) + f.cdata(msg, mss=536)), [(mk("sender_tampered_split"), "t1")]

    def retx_tampered(ctx, name, mss, seg):
        """Trusted OPN in mss-byte segments; segment seg is sent again with
        certificate bytes replaced by the marker (same sequence numbers)."""
        f = ctx.flow()
        steps = send(prelude(f))
        start = f.cnext
        msg = c_opn(ctx, name + "_opn")
        segs = f.cdata(msg, mss=mss)
        lo = seg * mss
        alt = bytearray(msg[lo:lo + mss])
        mark = mk(name)
        assert lo + 10 >= 76 and lo + 10 + len(mark) <= w.thumb_field_offset(ctx.mat.client)
        alt[10:10 + len(mark)] = mark
        retx = f.cdata(bytes(alt), seq=(start + lo) & 0xFFFFFFFF, advance=False)
        return steps + send(segs[:seg + 1] + retx + segs[seg + 1:]), [(mk(name), "t1")]

    @add("sender_retx_tampered_pending", "trusted OPN in 300-byte segments; segment 2 retransmitted with "
         "other certificate bytes before the thumbprint segment", "blocked",
         E("fwd", "fwd", "blocked", "blocked"),
         "the certificate bytes that leave the switch must be the checked ones")
    def _(ctx):
        return retx_tampered(ctx, "sender_retx_tampered_pending", 300, 1)

    @add("sender_retx_tampered_verified", "trusted OPN in 536-byte segments; segment 2 retransmitted with "
         "other certificate bytes after the OPN was allowed", "blocked",
         E("fwd", "fwd", "blocked", "blocked"),
         "the certificate bytes that leave the switch must be the checked ones")
    def _(ctx):
        return retx_tampered(ctx, "sender_retx_tampered_verified", 536, 1)

    @add("sender_chain_appended", "trusted client certificate followed by a CA certificate in the "
         "SenderCertificate (OPC UA Part 6), one segment", "fwd", E("fwd", "fwd", "blocked", "fwd"),
         "sender_check compares the whole ByteString; sender_check_v2 only the leaf")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "sender_chain_appended", sender=ctx.mat.client + ctx.mat.server)
        return send(prelude(f) + f.cdata(msg)), [(mk("sender_chain_appended"), "t1")]

    @add("sender_removed_mid_compare", "trusted OPN in 536-byte segments; the client certificate is removed "
         "from the switch after the first segment", "blocked", E("fwd", "fwd", "blocked", "blocked"),
         "receiver-only check: the server certificate is still trusted")
    def _(ctx):
        f = ctx.flow()
        steps = send(prelude(f))
        segs = f.cdata(c_opn(ctx, "sender_removed_mid_compare"), mss=536)
        steps += send(segs[:1])
        keep = [c for c in ctx.mat.allowed if c is not ctx.mat.client]
        steps.append(("cli", trust_cmds(ctx.variant, ctx.mat, keep)))
        steps += send(segs[1:])
        return steps, [(mk("sender_removed_mid_compare"), "t1")]

    @add("sender_large_trusted", "trusted client certificate above 2047 bytes, one jumbo segment", "fwd",
         E("fwd", "fwd", "blocked", "fwd"), "sender_check ladder holds at most 2047 bytes (limitation)")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "sender_large_trusted", sender=ctx.mat.large)
        return send(prelude(f) + f.cdata(msg)), [(mk("sender_large_trusted"), "t1")]

    @add("sender_large_split", "the same in 1448-byte segments (MTU 1500)", "fwd",
         E("fwd", "fwd", "blocked", "fwd"), "sender_check: certificate not in one segment (limitation)")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "sender_large_split", sender=ctx.mat.large)
        return send(prelude(f) + f.cdata(msg, mss=1448)), [(mk("sender_large_split"), "t1")]

    @add("sender_unknown_split", "untrusted client certificate, trusted server, 536-byte segments", "blocked",
         E("fwd", "fwd", "blocked", "blocked"), "receiver-only check forwards it by design")
    def _(ctx):
        f = ctx.flow()
        msg = c_opn(ctx, "sender_unknown_split", sender=ctx.mat.rogue)
        return send(prelude(f) + f.cdata(msg, mss=536)), [(mk("sender_unknown_split"), "t1")]

    return cases


# --------------------------------------------------------------------------
# Runner
# --------------------------------------------------------------------------

def read_sweep_ptr():
    out = Switch.cli(["register_read sweep_ptr 0"])
    m = re.search(r"sweep_ptr\[0\]\s*=\s*(\d+)", out)
    if not m:
        raise RuntimeError("cannot read sweep_ptr: " + out)
    return int(m.group(1))


def sweep_flow_table(socks):
    """Drive the sweep of expired slots once through the whole flow table:
    TCP frames that the switch drops (unknown destination MAC), until
    sweep_ptr has advanced by one round. Frames lost before the switch do
    not count, so the pointer, not the number of frames, decides."""
    frame = (Ether(src=CLI_ENDPOINT.mac, dst="02:00:00:00:99:99") /
             IP(src=CLI_ENDPOINT.ip4, dst=SRV_ENDPOINT.ip4) / TCP(sport=9, dport=9, flags="A"))
    raw = bytes(frame)
    last, done = read_sweep_ptr(), 0
    for _ in range(300):
        for _ in range(2048):
            socks["t0"].send(raw)
        time.sleep(0.2)
        cur = read_sweep_ptr()
        done += (cur - last) % FLOW_SLOTS_TOTAL
        last = cur
        if done >= FLOW_SLOTS_TOTAL + 8:
            return
    raise RuntimeError(f"sweep advanced only {done} slots")


def run_case(case, variant, ctx, socks, settle):
    Switch.cli(baseline_cmds(variant, ctx.mat) + (case.setup(variant) if case.setup else []))
    steps, markers = case.build(ctx)
    sniffers = {i: AsyncSniffer(iface=i, store=True) for i in ("t0", "t1")}
    for s in sniffers.values():
        s.start()
    time.sleep(0.4)
    for step in steps:
        if step[0] == "send":
            socks[step[1]].send(step[2])
            time.sleep(0.03)
        elif step[0] == "cli":
            time.sleep(0.2)
            Switch.cli(step[1])
        elif step[0] == "sleep":
            time.sleep(step[1])
        elif step[0] == "sweep":
            sweep_flow_table(socks)
    time.sleep(settle)
    captured = {i: [bytes(p) for p in s.stop() or []] for i, s in sniffers.items()}
    seen = [any(m in p for p in captured[iface]) for m, iface in markers]
    observed = "fwd" if all(seen) else ("blocked" if not any(seen) else "partial")
    events = read_events() if VARIANTS[variant]["v2"] else {}
    return observed, events


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--repo", default="/repo")
    ap.add_argument("--out", required=True)
    ap.add_argument("--variants", default="extraction,extraction_v2,sender_check,sender_check_v2")
    ap.add_argument("--cases", default="", help="comma-separated subset of case names")
    ap.add_argument("--settle", type=float, default=0.8, help="seconds to wait after the last frame")
    ap.add_argument("--debug-log", action="store_true", help="bmv2 debug log per variant (slow)")
    args = ap.parse_args()

    random.seed(20261027)
    os.makedirs(args.out, exist_ok=True)
    work = "/tmp/pkiota-p4sec"
    os.makedirs(work, exist_ok=True)

    mat = Material(server=gen_cert(work, "server", 2048), client=gen_cert(work, "client", 2048),
                   rogue=gen_cert(work, "rogue", 2048),
                   # application-instance-like extensions: ~1.65 KB, as the 4096-bit certificates
                   # of the cert-size campaign, so that the OPN does not fit in a 1448-byte segment
                   client4096=gen_cert(work, "client4096", 4096, ",".join(
                       ["URI:urn:pkiota:opcua:client4096"] +
                       [f"DNS:client4096-{i:02d}.plant.pkiota.example" for i in range(10)])),
                   oversize=random.Random(7).randbytes(2300),
                   large=gen_cert(work, "client_large", 4096, ",".join(
                       ["URI:urn:pkiota:opcua:client-large"] +
                       [f"DNS:client-large-{i:02d}.plant.pkiota.example" for i in range(24)])))
    assert LADDER_MAX < len(mat.large) <= 4096, len(mat.large)
    with open(os.path.join(args.out, "material.txt"), "w") as fh:
        for n in ("server", "client", "rogue", "client4096", "oversize", "large"):
            der = getattr(mat, n)
            fh.write(f"{n}: {len(der)} bytes, sha1 {thumb(der).hex()}\n")

    cases = case_list()
    if args.cases:
        wanted = set(args.cases.split(","))
        cases = [c for c in cases if c.name in wanted]

    setup_links()
    conf.verb = 0
    socks = {i: conf.L2socket(iface=i) for i in ("t0", "t1")}
    rows = []
    for variant in args.variants.split(","):
        src = os.path.join(args.repo, VARIANTS[variant]["src"])
        js = os.path.join(work, f"{variant}.json")
        run(["p4c-bm2-ss", "-o", js, src])
        sw = Switch(js, os.path.join(args.out, f"bmv2_{variant}.log"), args.debug_log)
        sw.start()
        try:
            Switch.cli([f"table_add dmac_forward forward_to_port {SRV_ENDPOINT.mac} => 2",
                        f"table_add dmac_forward forward_to_port {CLI_ENDPOINT.mac} => 1",
                        "table_add dmac_forward forward_to_port ff:ff:ff:ff:ff:ff => 2"])
            for n, case in enumerate(cases):
                ctx = Ctx(mat=mat, port=41000 + n, variant=variant)
                try:
                    observed, events = run_case(case, variant, ctx, socks, args.settle)
                    err = ""
                except Exception as exc:  # recorded as a failed case, the suite goes on
                    observed, events, err = "error", {}, str(exc).splitlines()[0][:200]
                expected = case.expect[variant]
                rows.append({"case": case.name, "variant": variant, "description": case.desc,
                             "secure": case.secure, "expected": expected, "observed": observed,
                             "pass": "yes" if observed == expected else "NO",
                             "secure_behaviour": "yes" if observed == case.secure else "no",
                             "events": " ".join(f"{k}={v}" for k, v in sorted(events.items())),
                             "note": (case.note + (" | " + err if err else "")).strip(" |")})
                print(f"[{variant}] {case.name}: expected {expected}, observed {observed}"
                      f"{'' if observed == expected else '  <-- MISMATCH'} {rows[-1]['events']}", flush=True)
        finally:
            sw.stop()

    fields = ["case", "variant", "description", "secure", "expected", "observed", "pass",
              "secure_behaviour", "events", "note"]
    with open(os.path.join(args.out, "results.csv"), "w", newline="") as fh:
        wr = csv.DictWriter(fh, fieldnames=fields)
        wr.writeheader()
        wr.writerows(rows)
    write_markdown(rows, cases, os.path.join(args.out, "results.md"))
    failed = [r for r in rows if r["pass"] != "yes"]
    print(f"{len(rows) - len(failed)}/{len(rows)} cases as expected")
    return 1 if failed else 0


def write_markdown(rows, cases, path):
    variants = list(dict.fromkeys(r["variant"] for r in rows))
    by = {(r["case"], r["variant"]): r for r in rows}
    lines = ["# Pk-IOTA P4 security tests (P1)", "",
             "Verdict = whether the OPN body (marker) left the switch. `secure` is the verdict of a "
             "correct enforcement; each variant cell is `observed` (✓ = as expected, ✗ = mismatch). "
             "For `extraction` (v1) the expected verdict is its known behaviour: `fwd` where `secure` is "
             "`blocked` is a reproduced bypass.", "",
             "| case | secure | " + " | ".join(variants) + " | note |",
             "|---|---|" + "---|" * len(variants) + "---|"]
    for c in cases:
        cells = []
        for v in variants:
            r = by.get((c.name, v))
            if r is None:
                cells.append("")
                continue
            mark = "✓" if r["pass"] == "yes" else "✗"
            bypass = " **(bypass)**" if r["observed"] == "fwd" and c.secure == "blocked" else ""
            cells.append(f"{r['observed']} {mark}{bypass}")
        lines.append(f"| `{c.name}` | {c.secure} | " + " | ".join(cells) + f" | {c.note} |")
    lines.append("")
    for v in variants:
        rs = [r for r in rows if r["variant"] == v]
        ok = sum(r["pass"] == "yes" for r in rs)
        sec = sum(r["secure_behaviour"] == "yes" for r in rs)
        lines.append(f"- `{v}`: {ok}/{len(rs)} as expected, {sec}/{len(rs)} with the secure verdict")
    open(path, "w").write("\n".join(lines) + "\n")


if __name__ == "__main__":
    sys.exit(main())

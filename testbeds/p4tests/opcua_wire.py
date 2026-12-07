"""OPC UA binary messages and TCP flows for the Pk-IOTA P4 security tests.

Only the parts the switch parses are encoded faithfully (message header,
asymmetric security header). The body that follows (sequence header and
encrypted OpenSecureChannel request/response) is replaced by a marker that
the tests look for on the egress side of the switch: if the marker leaves
the switch, the secret part of the OPN was forwarded.
"""
import random
import struct

from scapy.all import ARP, Dot1Q, Ether, IP, IPOption_Router_Alert, IPv6, Raw, TCP, fragment

POLICY_BASIC256SHA256 = b"http://opcfoundation.org/UA/SecurityPolicy#Basic256Sha256"
POLICY_NONE = b"http://opcfoundation.org/UA/SecurityPolicy#None"


def ua_bytes(value, length=None):
    """UA ByteString/String: int32 little-endian length (-1 = null) + bytes."""
    if value is None:
        return struct.pack("<i", -1 if length is None else length)
    return struct.pack("<i", len(value) if length is None else length) + value


def message(msg_type, body, chunk=b"F", size=None):
    total = 8 + len(body)
    return msg_type + chunk + struct.pack("<I", total if size is None else size) + body


def hel(url=b"opc.tcp://server:4840"):
    return message(b"HEL", struct.pack("<IIIII", 0, 65536, 65536, 0, 0) + ua_bytes(url))


def ack():
    return message(b"ACK", struct.pack("<IIIII", 0, 65536, 65536, 0, 0))


def opn_security_header(sender_cert, receiver_thumb, policy=POLICY_BASIC256SHA256,
                        policy_len=None, cert_len=None, thumb_field=None):
    """Asymmetric security header. thumb_field, if given, replaces the
    ReceiverCertificateThumbprint ByteString verbatim."""
    hdr = struct.pack("<I", 0) + ua_bytes(policy, policy_len) + ua_bytes(sender_cert, cert_len)
    hdr += thumb_field if thumb_field is not None else ua_bytes(receiver_thumb)
    return hdr


def secret_body(marker, length=600):
    reps = length // len(marker) + 1
    return (marker * reps)[:length]


def opn(sender_cert, receiver_thumb, marker, body_len=600, chunk=b"F", **kw):
    """OpenSecureChannel message; returns (bytes, offset of the body)."""
    sec = opn_security_header(sender_cert, receiver_thumb, **kw)
    msg = message(b"OPN", sec + secret_body(marker, body_len), chunk=chunk)
    return msg, 8 + len(sec)


def thumb_field_offset(sender_cert, policy=POLICY_BASIC256SHA256):
    """Offset of the ReceiverCertificateThumbprint ByteString in an OPN."""
    return 8 + 4 + 4 + len(policy) + 4 + (len(sender_cert) if sender_cert is not None else 0)


class Endpoint:
    def __init__(self, mac, ip4, ip6, port, iface):
        self.mac, self.ip4, self.ip6, self.port, self.iface = mac, ip4, ip6, port, iface


class TcpFlow:
    """A TCP connection between a client (switch port 1) and a server
    (switch port 2). Sequence numbers are tracked per direction."""

    def __init__(self, cli, srv, ipver=4, vlan=None, ip_options=None, cport=None, sport=None):
        self.cli, self.srv = cli, srv
        self.ipver, self.vlan, self.ip_options = ipver, vlan, ip_options
        self.cport = cport if cport is not None else cli.port
        self.sport = sport if sport is not None else srv.port
        self.cisn = random.getrandbits(32)
        self.sisn = random.getrandbits(32)
        self.cnext = (self.cisn + 1) & 0xFFFFFFFF
        self.snext = (self.sisn + 1) & 0xFFFFFFFF

    def _frame(self, from_client, tcp):
        src, dst = (self.cli, self.srv) if from_client else (self.srv, self.cli)
        eth = Ether(src=src.mac, dst=dst.mac)
        if self.vlan is not None:
            eth = eth / Dot1Q(vlan=self.vlan)
        if self.ipver == 6:
            l3 = IPv6(src=src.ip6, dst=dst.ip6)
        elif self.ip_options:
            l3 = IP(src=src.ip4, dst=dst.ip4, flags="DF", options=self.ip_options)
        else:
            l3 = IP(src=src.ip4, dst=dst.ip4, flags="DF")
        return eth / l3 / tcp

    def _tcp(self, from_client, flags, seq, ack, payload=b""):
        sp, dp = (self.cport, self.sport) if from_client else (self.sport, self.cport)
        t = TCP(sport=sp, dport=dp, flags=flags, seq=seq & 0xFFFFFFFF, ack=ack & 0xFFFFFFFF, window=65535)
        return t / Raw(payload) if payload else t

    def iface(self, from_client):
        return self.cli.iface if from_client else self.srv.iface

    def syn(self):
        return [(self.cli.iface, self._frame(True, self._tcp(True, "S", self.cisn, 0)))]

    def synack(self):
        return [(self.srv.iface, self._frame(False, self._tcp(False, "SA", self.sisn, self.cnext)))]

    def handshake(self):
        return self.syn() + self.synack()

    def data(self, from_client, payload, mss=None, cuts=None, seq=None, advance=True):
        """Segments carrying payload. cuts: explicit segment lengths; mss:
        fixed segment length. seq: first sequence number (default: next)."""
        start = (self.cnext if from_client else self.snext) if seq is None else seq
        ack = self.snext if from_client else self.cnext
        lengths = []
        if cuts:
            lengths = list(cuts)
            rest = len(payload) - sum(lengths)
            if rest > 0:
                lengths.append(rest)
        elif mss:
            lengths = [mss] * (len(payload) // mss) + ([len(payload) % mss] if len(payload) % mss else [])
        else:
            lengths = [len(payload)]
        out, off = [], 0
        for n in lengths:
            seg = payload[off:off + n]
            out.append((self.iface(from_client),
                        self._frame(from_client, self._tcp(from_client, "PA", start + off, ack, seg))))
            off += n
        if advance:
            end = (start + len(payload)) & 0xFFFFFFFF
            if from_client:
                self.cnext = end
            else:
                self.snext = end
        return out

    def cdata(self, payload, **kw):
        return self.data(True, payload, **kw)

    def sdata(self, payload, **kw):
        return self.data(False, payload, **kw)


def fragments(frames, size=512):
    """Split each IPv4 frame into IP fragments (keeps the Ethernet header)."""
    out = []
    for iface, frame in frames:
        eth = frame[Ether]
        for frag in fragment(frame[IP], fragsize=size):
            out.append((iface, Ether(src=eth.src, dst=eth.dst) / frag))
    return out


def arp_request(cli, target_ip, marker):
    return [(cli.iface, Ether(src=cli.mac, dst="ff:ff:ff:ff:ff:ff") /
             ARP(op=1, hwsrc=cli.mac, psrc=cli.ip4, pdst=target_ip) / Raw(marker))]


def raw_ethertype(cli, srv, ethertype, marker):
    return [(cli.iface, Ether(src=cli.mac, dst=srv.mac, type=ethertype) / Raw(marker * 4))]


ROUTER_ALERT = [IPOption_Router_Alert()]

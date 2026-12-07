# Pk-IOTA data plane, fail-closed variants

| File | Content |
| --- | --- |
| `pkiota_v2_core.p4` | The program (v1model, bmv2). Not compiled directly. |
| `extraction_v2.p4` | Receiver-thumbprint check, fail-closed. |
| `sender_check.p4` | `extraction_v2` plus an exact match of the SenderCertificate (one segment). |
| `sender_check_v2.p4` | `extraction_v2` plus the SenderCertificate check by serial number and block comparison (any number of segments). |
| `build.sh` | Compiles the three into `build/<variant>.json` and `build/<variant>.p4info.txtpb`. |
| `flatten.sh` | Writes a self-contained copy (no local `#include`), e.g. a lab's `active.p4`. |

```bash
docker run --rm -v "$PWD":/w -w /w --entrypoint bash kathara/p4 ./build.sh
./flatten.sh extraction_v2 ../1client_1server/s1/active.p4
```

Tested with `kathara/p4@sha256:62d4511908530028e275420b644d05e45ed9b4f5d786b56a63b5fb287dcce6ef`
(p4c 1.2.5.11, bmv2 1.15.0); packet-level tests in [`../p4tests`](../p4tests/README.md).

The measured variants `ip_forward`, `opcua_forward` and `extraction`
(`<lab>/s1/opcua_extraction.p4`, "v1") are unchanged.

## Why a v2

`opcua_extraction.p4` (v1) checks the ReceiverCertificateThumbprint of an OPN only if the whole
OpenSecureChannel header is in one TCP segment that starts with it, on TCP port 4840, in an
untagged IPv4 packet without options. In all other cases it forwards the OPN without any check
(its parser errors are not handled). An adversary that is the peer of the connection (rogue
server or rogue client) triggers this at will, e.g. by advertising a small MSS: the OPN of the
honest endpoint is then split before the thumbprint and reaches the adversary. The P1 tests
reproduce 18 such cases in which v1 forwards an OPN that a correct check blocks (plus 3 policy or by-design cases: SecurityPolicy None, rogue client OPN, untracked flow); see `tests/TESTBEDS/p4_security_<date>/results.md`.

## Design of `extraction_v2`

- **Recognition.** OPC UA is recognised on any TCP port by the message type at a message
  boundary (`HEL ACK ERR RHE OPN MSG CLO`).
- **L2/L3/L4.** 802.1Q (one tag), IPv4 with options, IPv6 and TCP options are parsed, and all
  lengths are computed on 32 bits. The following are dropped:
  - QinQ;
  - IPv6 extension headers;
  - TCP over IPv4 fragments;
  - malformed IPv4/TCP lengths;
  - any parser error.
- **OPN validation.**
  - The SecurityPolicyUri must be 0..255 bytes.
  - The SenderCertificate is either -1 (SecurityPolicy None, see `pkiota_policy`) or at most
    16384 bytes (2047 for `sender_check`; for `sender_check_v2` its leaf certificate at most
    4096).
  - The ReceiverCertificateThumbprint must be 20 bytes. A -1 length (Sign mode) is decided by
    `pkiota_policy`; any other length is a drop.
  - An OPN chunk must be final (`F`), and its header up to the certificate length must be in
    one segment.
- **Per-direction TCP flow state.** Registers `flow_*` hold 2 ways × 16384 slots, with an
  exact key (source, destination, ports; IPv4 as `::ffff:a.b.c.d`). The state machine:

  | State | Behaviour |
  | --- | --- |
  | SYN / SYN-ACK | The direction becomes TRACK, with the next message boundary at ISN+1. A SYN does not reset a DENIED or PENDING direction (it is dropped). Data in a SYN is dropped. |
  | TRACK | At the boundary the message header is parsed. If the boundary is inside the segment (a retransmission that starts in an earlier message), the packet is resubmitted and parsed at that offset. A first boundary that is not OPC UA makes the flow NON_OPCUA (forwarded). A later one makes it DENIED. Before the OPN, HEL/ACK/ERR/RHE must be complete and alone in the rest of the segment (defeats HEL+OPN coalescing). A gap is a drop. |
  | OPN at a boundary | If the thumbprint is in the segment: lookup, then VERIFIED or DENIED. Otherwise PENDING, remembering the sequence number of the thumbprint ByteString. |
  | PENDING | Segments that end before the missing thumbprint bytes are forwarded: they hold only public header and certificate bytes. The segment that holds them is resubmitted with the offset, and the bytes are read. A thumbprint split across two segments is reassembled. Segments after a gap are dropped. |
  | VERIFIED | Everything is forwarded. An OPN at the start of a segment (channel renewal) is checked again, so a revocation also blocks renewals. |
  | DENIED | Every segment with payload is dropped. |
  | No state (SYN not seen) | `pkiota_flow_policy`: payload is dropped (default). With `allow_untracked=1`, an OPN at the start of a segment allocates a slot and is handled as above; other payload is forwarded. |

  Pure ACK/FIN/RST segments are always forwarded. A forwarded FIN or RST (with or without
  payload) marks the slot of its direction reusable, except when it is DENIED or PENDING; a RST
  also closes the other direction of the connection, and a FIN half-closes it. A slot is
  reusable when idle for 300 s (`FLOW_IDLE_US`), when half-open (a SYN and no payload yet)
  for 10 s (`FLOW_EMBRYO_US`), and when half-closed (its peer sent FIN) and idle for 60 s
  (`FLOW_HALF_US`, as the `close_wait` timeout of Linux conntrack). If both ways are busy, the
  SYN is dropped.
- **Flow-table exhaustion.** A source address may hold at most `src_quota` live slots
  (`pkiota_flow_limits`, default 1024). The register `src_slots` (4096 counters, per hashed
  source address) holds the number of slots with the flag `FL_COUNTED`, and every write-back
  keeps the two consistent: a live slot counts, a closed one does not. A slot stops counting
  when its direction is closed (its own FIN/RST, or a RST of its peer), when another flow
  reuses it, or when a sweep finds it expired: the first pass of every TCP packet visits the
  next slot of the table (`sweep_ptr`), so a full round takes 2 × 16384 packets. A source at
  its quota cannot take a new slot (SYN dropped, `SRC_QUOTA`), nor take back one of its expired
  slots (the segment is dropped and the slot left as it is), so the sweep does not open a way
  around the quota. Each direction counts for its own sender, so a server counts the
  directions of its replies: `src_quota` must exceed the number of concurrent connections of
  the busiest endpoint. With `src_guard` in strict mode (no spoofing), an adversary therefore holds
  at most `src_quota` of the 2 × 16384 slots, and its half-open slots return to the pool
  after 10 s. Without the quota and the half-open expiry, a 60 s SYN flood from one host
  blocked new legitimate connections for about 290 s (probe of 2026-11-20,
  `tests/TESTBEDS/campaign_20261029/dos_probe_*`).

  A first version counted a slot until its own FIN/RST or its reuse. Directions that end
  otherwise (a SYN refused by a RST of the peer or never answered, a connection aborted by the
  peer, an idle one) kept counting, and a device that opens connections at a steady rate
  reached its quota: in the OT-Security testbed the OpenPLC, which polls a Modbus device every
  250 ms, was locked out after about 200 s (campaign of 2026-11-20, superseded). The P1 cases
  `src_quota_*` cover each way a slot stops counting.
- **Legacy endpoints.** `legacy_src` / `legacy_dst` (keys: source / destination address) add
  the policies of their entry (`set_legacy(allow_none, allow_sign)`) to those of
  `pkiota_policy`, for an OPN from or to a device that cannot use Sign&Encrypt.
- At most one resubmission per packet is needed; more than 2 is a drop (24 for
  `sender_check_v2`, one per certificate block).

## Design of `sender_check`

The SenderCertificate must be entirely in the segment that holds the OPN header and must
match `sender_cert_table`, in addition to every `extraction_v2` check. bmv2 has no SHA-1, and
CRC or other linear hashes are not collision resistant, so the match is on the certificate
bytes themselves.

## Design of `sender_check_v2`

The controller installs every trusted certificate of the ledger in two tables: `trusted_serial`
maps its serialNumber to an id and its DER length, `cert_block` holds its DER in 256-byte
blocks. The switch:

1. **Reads the serial.** In the segment of the OPN header it parses the DER prefix of the
   SenderCertificate (Certificate and tbsCertificate SEQUENCE headers in the 0x81/0x82 length
   forms, version v3, serialNumber of 1..21 octets: at most 36 bytes, which must be in that
   segment). Anything else is malformed and dropped.
2. **Selects the certificate.** The serial (length and value, exact match) must be in
   `trusted_serial`, with the same DER length as the leaf in the packet. Otherwise the
   direction is DENIED (`SENDER_DENIED`). The serial only selects which certificate to
   compare with; it is not the check.
3. **Compares the leaf.** Every leaf byte, in this segment and in the following ones, is
   compared with the block that holds it (one resubmission per block, resubmission mode
   `RS_CERT`). A difference denies the direction (`SENDER_MISMATCH`), and so does a block no
   longer in the table (revocation during the comparison). The per-flow registers
   `flow_cert_id`, `flow_cert_seq`, `flow_cert_len` and `flow_cert_next` hold the certificate
   and the first byte not yet compared. A segment that starts after it is dropped (gap).
   Retransmitted certificate bytes are compared again, also on a VERIFIED direction:
   endpoints drop segments with a bad TCP checksum that the switch (which does not verify
   checksums) has already inspected, so the bytes they accept may be those of a later copy.
4. **Reads the receiver thumbprint**, as `extraction_v2` does, only after the whole leaf
   matched.

Bytes after the leaf in the SenderCertificate ByteString (the CA chain that OPC UA Part 6
allows) are not inspected: the OPN is signed with the key of the leaf.

The controller (`blockEntries()` in `controller/internal/ctl/switch.go`):
- uses as id the position of the issuance in the ledger (never reused);
- installs one certificate per serial: if two active certificates have the same serial, the
  one issued first is installed and the other is reported as skipped (it stays untrusted as a
  sender);
- writes the blocks before the serial entry and the thumbprint, and on removal deletes the
  serial entry first and the blocks last.

## Control-plane interface

| P4Info name | Key (bits) | Actions | Default |
| --- | --- | --- | --- |
| `MyIngress.thumbprint_table` | `hdr.opcua_security_hdr_thumb.receiverCertificateThumbprint` (160, exact; same name as v1) | `NoAction` (allow), `MyIngress.drop` | `drop`, size 1024 |
| `MyIngress.sender_cert_table` (sender_check) | `meta.cert_len` (16), `meta.c256_0`…`meta.c256_6` (2048 each), `meta.c128` (1024), `meta.c64` (512), `meta.c32` (256), `meta.c16` (128), `meta.c8` (64), `meta.c4` (32), `meta.c2` (16), `meta.c1` (8), all exact | `NoAction` (allow), `MyIngress.drop` | `drop`, size 1024 |
| `MyIngress.trusted_serial` (sender_check_v2) | `meta.serial_len` (8), `meta.serial` (168: the serialNumber content octets, big-endian), both exact | `MyIngress.set_sender(id: 32, len: 16)`, `MyIngress.drop` | `drop`, size 1024 |
| `MyIngress.cert_block` (sender_check_v2) | `meta.blk_id` (32), `meta.blk_idx` (8), both exact | `MyIngress.set_block(data: 2048)`: bytes `[256 k, 256 k + 256)` of the DER, big-endian (the last block is shorter) | `drop`, size 16384 |
| `MyIngress.dmac_forward` | `hdr.ethernet.dstAddr` (48, exact) | `MyIngress.forward_to_port(egress_port: 9)`, `MyIngress.drop` | `drop`, size 256 |
| `MyIngress.pkiota_policy` | keyless | `MyIngress.set_policy(allow_none: 1, allow_sign: 1)` | `set_policy(1, 0)` |
| `MyIngress.pkiota_flow_policy` | keyless | `MyIngress.set_flow_policy(allow_untracked: 1)` | `set_flow_policy(0)` |
| `MyIngress.pkiota_flow_limits` | keyless | `MyIngress.set_flow_limits(src_quota: 16)` | `set_flow_limits(1024)` |
| `MyIngress.legacy_src` | `meta.k_src` (128, exact) | `MyIngress.set_legacy(allow_none: 1, allow_sign: 1)`, `NoAction` | `NoAction`, size 1024 |
| `MyIngress.legacy_dst` | `meta.k_dst` (128, exact) | `MyIngress.set_legacy(allow_none: 1, allow_sign: 1)`, `NoAction` | `NoAction`, size 1024 |
| `MyIngress.src_guard` | `standard_metadata.ingress_port` (9, exact), `meta.k_src` (128, lpm) | `MyIngress.guard_pass`, `MyIngress.guard_drop` | `guard_pass`, size 1024; applied on the first pass only (bmv2 does not keep the ingress port of a resubmitted packet) |

Other runtime objects:
- the counter `MyIngress.pkiota_events` (32 packet counters, reason codes below);
- the registers `MyIngress.flow_src`, `flow_dst`, `flow_ports`, `flow_state`, `flow_flags`,
  `flow_next`, `flow_thumb_seq`, `flow_thumb_have`, `flow_thumb_part`, `flow_ts` and
  `src_slots` (and, in `sender_check_v2`, `flow_cert_id`, `flow_cert_seq`, `flow_cert_len`,
  `flow_cert_next`).
- table sizes: `thumbprint_table` 16384 (`THUMB_SLOTS`), `trusted_serial` 16384 and
  `cert_block` 262144 (`CERT_SLOTS`, 16 blocks each) in `sender_check_v2`.

**`sender_cert_table` key of a DER certificate of n ≤ 2047 bytes:**
1. `cert_len = n`.
2. Let q = n div 256. Chunk `c256_i` = bytes `[256 i, 256 i + 256)` for i < q, and 0 for
   i ≥ q.
3. Let r = n mod 256. Cut the remaining r bytes, in order, into pieces of 128, 64, 32, 16, 8,
   4, 2 and 1 bytes: a piece is present only if the corresponding bit of r is set. A present
   piece is the next bytes of the certificate; an absent one is 0.
4. Every chunk is a big-endian integer of its width. Reference implementation:
   `ladder_keys()` in `../p4tests/p4sec.py`.

**`simple_switch_CLI` equivalents:**

```
table_add thumbprint_table NoAction 0x<sha1 of DER> =>
table_add sender_cert_table NoAction <cert_len> <c256_0> ... <c256_6> <c128> ... <c1> =>
table_add trusted_serial set_sender <serial_len> 0x<serial> => <id> <DER length>
table_add cert_block set_block <id> <k> => 0x<block k>
table_set_default pkiota_policy set_policy <allow_none> <allow_sign>
table_set_default pkiota_flow_policy set_flow_policy 1    # e.g. pcap replays without SYN
table_set_default pkiota_flow_limits set_flow_limits 256  # flow slots per source address
table_add legacy_dst set_legacy 0x00000000000000000000ffff0a000009 => 1 0   # 10.0.0.9 may use None
table_add src_guard guard_pass <port> 0x00000000000000000000ffff0a000000/120 =>   # 10.0.0.0/24
table_set_default src_guard guard_drop                   # strict anti-spoofing
```

**`pkiota_events` reason codes**

| # | Event | # | Event |
| ---: | --- | ---: | --- |
| 0 | OPN allowed | 13 | Sign mode, dropped |
| 1 | OPN denied (thumbprint not in table) | 14 | SenderCertificate not in `sender_cert_table` / serial not in `trusted_serial` |
| 2 | OPN pending (thumbprint in a later segment) | 15 | SenderCertificate not in the segment (sender_check) |
| 3 | malformed / parser error | 16 | payload of an untracked flow, dropped |
| 4 | TCP over IPv4 fragment | 17 | flow table full, SYN dropped |
| 5 | unsupported L2/L3 (QinQ, IPv6 extension header) | 18 | resubmission limit |
| 6 | segment of a denied direction | 19 | unexpected message (MSG/CLO before the OPN, non-OPC UA boundary) |
| 7 | out of window (gap) | 20 | `src_guard` drop |
| 8 | control message not alone in its segment | 21 | SYN with data |
| 9 | SenderCertificate too large | 22 | resubmission |
| 10 | SecurityPolicy None, allowed | 23 | direction classified as non-OPC UA |
| 11 | SecurityPolicy None, dropped | 24 | invalid thumbprint length |
| 12 | Sign mode, allowed | 25 | pending OPN on an untracked flow without free slot |
| | | 26 | SenderCertificate differs from the trusted one (sender_check_v2) |
| | | 27 | source address at its flow-slot quota, SYN dropped |

## Limitations

- **Spoofing.** Stream tracking assumes that nobody else can send segments with an endpoint's
  address and ports. This is the switch-port deployment assumption of the formal model. Enforce
  it with `src_guard` in strict mode. Otherwise an attacker able to spoof the victim's 4-tuple
  can desynchronise the boundary tracking (TCP insertion).
- **Renewal coalesced after a MSG.** On a VERIFIED direction, a renewal OPN that is not at
  the start of a segment is not checked again.
- **Coalesced control messages.** Before verification, an honest control message coalesced
  with other data is dropped (fail-closed).
- **sender_check certificate size.** The certificate must be ≤ 2047 bytes and entirely in the
  first OPN segment:
  - at MTU 1500, certificates up to ~1.3 KB (typically 2048-bit RSA);
  - the 4096-bit certificates of the cert-size campaign (~1.65 KB) need a larger MTU.
  `sender_check_v2` removes both limits (leaf certificates up to 4096 bytes, any MTU); it needs
  the first 36 bytes of the certificate in the OPN header segment.
- **sender_check_v2 serial numbers.** Two trusted certificates cannot share a serial number
  (the controller installs the first one issued). Application instance certificates of OPC UA
  stacks and GDSs have random serials; hand-made certificates with a fixed serial must be
  regenerated.
- **Retransmitted first segment of a split OPN.** On a VERIFIED direction an OPN at the start
  of a segment is checked again as a renewal. If it is a spurious retransmission of the first
  segment of an OPN split over several segments, the direction goes back to PENDING and waits
  for the thumbprint bytes, which the sender does not send again once they are acknowledged:
  the connection stalls (availability, not a bypass; `extraction_v2` and `sender_check_v2`).
- **Flow table capacity.** 2 × 16384 slots. A SYN flood can exhaust them (denial of service,
  not a bypass).
- **Pipeline reload.** Reloading the pipeline resets the registers, so established flows
  become untracked. In the default strict mode their payload is dropped until they reconnect.
  The controller should not re-push an unchanged pipeline.
- **SecurityPolicy None.** It is allowed by default, because GetEndpoints needs it. Servers
  must not expose None endpoints, or the operator sets `allow_none = 0`.
- **Uninspected traffic.** IPsec and other non-TCP protocols are not inspected. TCP Fast Open
  (data in SYN) is dropped.

# P1: packet-level security tests of the P4 data planes

The suite plays crafted TCP/OPC UA frames through `simple_switch` (bmv2) and checks what
leaves the switch. It covers the three variants:
- `extraction`: v1, `1client_1server/s1/opcua_extraction.p4`;
- `extraction_v2`;
- `sender_check` (both in [`../p4src`](../p4src/README.md)).

```bash
testbeds/p4tests/run_p4_security_tests.sh                 # all variants, all cases
testbeds/p4tests/run_p4_security_tests.sh -- --variants extraction_v2 --cases split_mss536_denied --debug-log
```

The launcher starts a throwaway `kathara/p4` container (`pkiota-p4-sec`) with 2 CPUs, 4 GB,
`NET_ADMIN`/`NET_RAW` and the repository mounted read-only. Inside it, `p4sec.py`:
1. generates the certificates with openssl: server, client and rogue are 2048-bit (~790 B);
   client4096 is ~1.7 KB with extensions;
2. compiles each variant with `p4c-bm2-ss`;
3. connects switch port 1 to `t0` (client side) and port 2 to `t1` (server side) with veth
   pairs at MTU 9500, offloads off;
4. for each case:
   - programs the tables (`thumbprint_table` with the server and client thumbprints,
     `sender_cert_table` with their certificates);
   - resets the flow registers and `pkiota_events`;
   - sends the frames with scapy and captures `t0`/`t1`.

**Verdict.** The body of every OPN carries a marker standing in for the encrypted nonce. The
verdict is `fwd` if the marker of the case left the switch, `blocked` if it did not, and
`partial` if only some of several markers did.

**What each row records:**
- `secure`: the verdict of a correct enforcement;
- `expected`: what the variant should do; for v1 this is its known behaviour, so `fwd` on a
  `secure = blocked` row is a reproduced bypass;
- `events`: the `pkiota_events` counters of the case (v2 variants), naming the mechanism that
  decided.

**Output:** `tests/TESTBEDS/p4_security_<date>/`:

| File | Content |
| --- | --- |
| `results.csv` | One row per case and variant. |
| `results.md` | Summary table. |
| `material.txt` | Certificate sizes and SHA-1 thumbprints. |
| `image.txt` | The image digest. |
| `run.log` | Console output of the run. |

The exit status is 0 only if every case matches its expectation.

| Case group | What it covers |
| --- | --- |
| `allowed_opn`, `denied_opn`, `full_handshake_allowed`, `rogue_client*` | basic receiver check, both directions |
| `port_not_4840`, `ipv4_options*`, `ipv4_fragments`, `vlan_8021q`, `ipv6_*`, `len16_overflow` | where v1 does not look |
| `split_*`, `thumb_straddle_*`, `out_of_order_*`, `denied_body_spill` | OPN over several TCP segments (small MSS, 4096-bit certificate at MTU 1500) |
| `hel_opn_coalesced_*`, `partial_ack_retx_*`, `syn_reset_after_deny` | OPN not at the start of a segment, state manipulation |
| `policy_uri_300`, `thumb_len_32`, `sign_mode_*`, `none_policy_*`, `cert_len_huge`, `sender_cert_2300B` | length validation and policy knobs |
| `renewal_after_removal` | revocation applies to channel renewals |
| `untracked_*` | flows whose SYN the switch did not see |
| `non_opcua_flow`, `arp`, `non_ip_ethertype` | other traffic is unaffected |
| `none_policy_legacy_endpoint`, `none_policy_other_legacy` | per-endpoint exceptions for legacy devices (`legacy_src` / `legacy_dst`) |
| `src_quota_exceeded`, `src_quota_closed_released` | flow-table exhaustion: per-source slot quota, slots released by FIN |
| `src_quota_peer_rst_released`, `src_quota_aborted_by_server`, `src_quota_fin_with_data_released` | a slot stops counting when the peer refuses (RST to the SYN) or aborts the connection, and when the last data carry the FIN |
| `src_quota_embryo_expired`, `src_quota_closed_by_server` | expired slots stop counting (sweep of the flow table): a SYN never answered (10 s), a direction whose peer sent FIN (60 s); the cases wait for the expiry and drive one sweep round with dropped frames |
| `src_quota_expired_retaken` | a source at its quota cannot resume an expired slot (no way around the quota through the sweep) |
| `strict_guard_split_allowed`, `strict_guard_spoofed` | strict `src_guard`: resubmitted segments pass, spoofed sources are dropped |

# T1: throughput and session churn (`run_throughput.sh`)

`run_throughput.sh` measures how many packets and secure-channel openings per second each data
plane forwards on bmv2.
- **Setup.** `simple_switch` (log off) runs in a kathara/p4 container with two veth pairs.
  `tcpreplay` runs in `loriringhio97/tcpreplay` in the same network namespace and sends the
  workloads that `p4tput.py prepare` builds, at fixed packet rates.
- **Workloads.** Both have 1000 complete OPC UA connections from distinct client addresses,
  interleaved 128 at a time:
  - `churn`: TCP handshake, HEL/ACK, OPN request and response with trusted 2048-bit
    certificates, FIN;
  - `steady`: the same connections plus 10 MSG request/response pairs each.
- **Measurement.** tcpdump on the outer veth ends records what enters and what leaves the
  switch. `common_pcap_analysis` gives, for every variant, workload and rate, the delivered
  fraction and the latency per class (`throughput.csv`).
- **Host load.** The containers are named `pkiotatput_*`, so `lib_host_load.sh` counts them as
  the measured system and records their CPU and memory (`containers.txt`).

```bash
testbeds/p4tests/run_throughput.sh --out tests/TESTBEDS/throughput_<date> \
  [--variants ip_forward,opcua_forward,extraction,extraction_v2,sender_check_v2] \
  [--rates 100,250,500,1000,2000,4000,8000,16000]
```

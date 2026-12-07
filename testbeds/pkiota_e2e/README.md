# Pk-IOTA end-to-end lab

This lab runs the full Pk-IOTA chain in Kathara, from the ledger to the
controller to the P4 switch to the OPC UA endpoints. It tests every security
claim of the paper, and of the formal model, with real OPC UA sessions and
real attacks. It also measures how long issuance and revocation take to
reach the switch.

```
            management 100.0.1.0/24 (P4Runtime with mutual TLS)
   ledger 100.0.1.20 ─────── ctl 100.0.1.10 ─────── s1 100.0.1.1:50051
   anvil | iota-localnet     controller + GUI :3333  simple_switch_grpc --no-p4
   (+ admin tools)           (bridged: host :3333)        │ port1  port2  port3
                                                          h1     h2     m1
                                                       client  server  adversary
                                                      10.0.0.1 10.0.0.2 10.0.0.3
```

| Device | Image | Role |
|---|---|---|
| `s1` | `kathara/p4` | Compiles the selected variant (`active.p4`) and starts `simple_switch_grpc` without a program; the controller installs it. |
| `ctl` | `loriringhio97/pkiota-controller:v1` (`testbeds/images/pkiota-controller`) | Pk-IOTA controller (`controller/`), PKI of the management network, web GUI. |
| `ledger` | `loriringhio97/pkiota-ledger:v1` (`testbeds/images/pkiota-ledger`) | anvil + `PkIotaRegistry`, or iota-localnet + `pkiota::registry`. Also hosts the administrator scripts (`IOTA_src/admin`). |
| `h1`, `h2`, `m1` | `loriringhio97/asyncua:v1` | OPC UA client, server and adversary (`shared/pkiota_ua.py`). |

- **Endpoints accept any peer certificate.** As in the formal model, the
  only trust check is the switch's.
- **Offloads are off.** TSO, GSO and GRO are disabled on the data-plane
  interfaces, so the switch sees real MSS-sized segments.
- **Each run gets its own copy.** The runner copies the lab into the output
  directory, so runtime files never touch the repository.

## Running

```bash
# one run (ledger: evm | move | file | evm-testnet | move-testnet)
testbeds/pkiota_e2e/run_pkiota_e2e.sh --ledger evm --variant extraction_v2 [--prop 300] [--scenarios E1,E2]
testbeds/pkiota_e2e/run_pkiota_e2e.sh --ledger file --variant extraction_v2 --scenarios E2 --scale 10,100,1000,10000
# every ledger x variant, then the summary tables
testbeds/pkiota_e2e/run_matrix.sh --prop 300
python3 testbeds/pkiota_e2e/analyze_pkiota_e2e.py tests/TESTBEDS/pkiota_e2e_<date>
```

**Variants.**
- `extraction_v2` and `sender_check` come from `testbeds/p4src`.
- `extraction` (v1) is `testbeds/1client_1server/s1/opcua_extraction.p4`.
- `ip_forward` has no check at all.

**GUI.** It is published on the host at `http://localhost:3333`. The user is
`admin`, and the password is in `<run>/lab/shared/pkiota/gui-password`. From
a remote server, open a tunnel:
`ssh -p 22006 -L 3333:localhost:3333 root@<server>` and keep the lab up with
`--keep`.

**Testnets.** `evm-testnet` and `move-testnet` use the free public testnets.
- The administrator is a testnet key stored in `$REPO/.secrets/`, outside the
  results; `put_secret` copies it into the ledger container.
- Since October 2026 the testnet faucet is a website with a captcha
  (https://faucet.testnet.iota.cafe): fund the address of
  `.secrets/iota-testnet-client.yaml` there.
- For `evm-testnet`, `IOTA_src/admin/testnet/fund_evm.mjs` moves IOTA from
  that L1 key to a testnet-only EVM key (L1 → L2 deposit, `@iota/isc-sdk`).
  The EVM key is kept in `.secrets/evm-testnet-admin.json`, so a rerun reuses
  its L2 balance and deposits again only below 0.5 IOTA.
- The IOTA EVM RPC has no `eth_feeHistory`/`eth_maxPriorityFeePerGas`, so the
  admin scripts send legacy (gasPrice) transactions there (`EVM_LEGACY=1`).

## Scenarios and expected outcomes

`ok` means the session is established. For an attack, `ok` means the attack
succeeds. The expected outcome depends on the variant.

| ID | Scenario | ip_forward | extraction (v1) | extraction_v2 | sender_check |
|---|---|---|---|---|---|
| E1 | legitimate session, empty ledger | ok | fail | fail | fail |
| E2 | legitimate session after issuance | ok | ok | ok | ok |
| E2b | same, OPN split over TCP segments (MSS 536) | ok | ok (unchecked) | ok | fail (certificate split: limitation) |
| E3 | rogue server (own certificate) | ok | fail | fail | fail |
| E4 | rogue client (own certificate) | ok | fail | fail | fail |
| E11 | rogue client OPN delivered to the server | ok | ok | ok | fail |
| E5 | middleperson, rogue certificates on both sides | ok | fail | fail | fail |
| E10a | rogue client advertising MSS 536 | ok | **ok (bypass)** | fail | fail |
| E10b | rogue server on port 4841 | ok | **ok (bypass)** | fail | fail |
| E10c | rogue server advertising MSS 536 | ok | **ok (bypass)** | fail | fail |
| E12 | SecurityPolicy None session (server exposes only SignAndEncrypt) | fail | fail | fail | fail |
| E6 | new session after revoking the client certificate | ok | fail | fail | fail |
| E6b | session held across channel renewals (4 s lifetime) survives the revocation | ok | fail | fail | fail |
| E7 | new client certificate after a revocation | ok | ok | ok | ok |
| E7r | re-issuing a revoked certificate | refused by the ledger (all) | | | |
| E8 | session after the ledger notAfter (controller removes the entry) | ok | fail | fail | fail |
| E9 | rogue client after a non-administrator issuance attempt (local ledgers) | ok | fail | fail | fail |
| W1 | a certificate with a 1024-bit RSA key is issued: the controller lists it as rejected (certificate policy) | rejected (all) | | | |
| A1 | administrator rotation (local ledgers): a certificate issued by the new administrator; the old key is refused (A1old); the role is then handed back | ok | ok | ok | ok |
| D1 | legitimate session right after a 30 s SYN flood from the adversary's own address (flow-table exhaustion) | ok | ok | ok | ok |
| D2 | the same with spoofed source addresses (strict `src_guard` in the v2 labs) | ok | ok | ok | ok |
| R1 | controller restart: legitimate / rogue session; session held across the restart | ok / ok / ok | ok / fail / ok | ok / fail / ok | ok / fail / ok |
| R2 | switch restart: legitimate (recovery time recorded) / rogue session | ok / ok | ok / fail | ok / fail | ok / fail |
| G1 | GUI on host port 3333: 401 without credentials, 200 with them | ok | ok | ok | ok |

**Formal counterparts** (`formal_verification/pk-iota`):
- E3, E4, E5 correspond to `Rogue_*_exists` / `Middleperson_exists`.
- E11 corresponds to `No_Rogue_Client` (falsified for the receiver check,
  verified for `SENDER_CHECK`).
- E6 and E6b correspond to `Revocation_*`.
- E10 corresponds to configuration `FAIL_OPEN` (v1) versus the default
  fail-closed one (v2).

## Outputs

Each run directory contains:
- `results.jsonl` (one line per scenario, with the raw client JSON);
- `admin_actions.jsonl` (`t_submit` / `t_confirmed` of every ledger
  transaction);
- `ctl_events.jsonl` (the controller's ledger events and table changes, with
  timestamps);
- the controller, switch and ledger logs, `final_state.json`, the
  `pkiota_events` counters (`counters.json`) and the GUI pages (G1).

`analyze_pkiota_e2e.py` writes:
- `scenarios.md`;
- `propagation.csv`, one row per issue/revoke with raw timestamps.
  Propagation is computed from timestamps taken on one host (the containers
  share its clock), and no sample is altered or discarded. Every transaction
  of `--prop` is sent after a random pause of 0-1 s, so that its phase with
  respect to the block timer and the controller poll is uniform (a fixed
  phase biases the mean);
- `propagation_summary.{csv,md}`, with the submit → confirmed, submit → seen
  by the controller and submit → switch updated delays.

**Trust-set scalability (`--scale`, file ledger).** The trusted set grows to each size of the
list with ECDSA P-256 certificates. At each size the runner measures:
- the time until every certificate is installed on the switch;
- 10 sessions with a real certificate;
- 10 issue+revoke propagations;
- a controller restart, up to a fully resynchronised switch.

The results are in `scale.csv`. The controller memory is taken from `containers.txt`, where
`lib_host_load.sh` records the CPU and memory of every device every 10 s.

**Without the flow-table protections** (probe of 2026-11-20 on the code of 2026-10-29), a 60 s
SYN flood from the adversary blocked new legitimate sessions for about 290 s
(`tests/TESTBEDS/campaign_20261029/dos_probe_*`). D1 and D2 check the protections that remove
this: the per-source quota, the 10 s expiry of half-open slots and strict `src_guard`.

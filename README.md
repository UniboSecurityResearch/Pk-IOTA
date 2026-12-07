<!--
    Copyright (C) 2025 Lorenzo Rinieri, Giacomo Gori

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program.  If not, see <https://www.gnu.org/licenses/>.
-->
# Pk-IOTA

Pk-IOTA is a research prototype for securing OPC UA communications in Industry 4.0 by combining:
- programmable data-plane validation (P4 switches), and
- decentralized certificate management workflows built on IOTA.

This repository contains both the implementation and the reproducibility artifacts used for overhead evaluation and formal analysis.

## What Is In This Repository

```
administrator ──tx──► IOTA ledger ──events──► controller ──P4Runtime (mTLS)──► P4 switch ──► OPC UA endpoints
 (IOTA_src/admin)   (IOTA_src/evm, move)     (controller/, GUI :3333)        (testbeds/p4src)
```

### Top-level layout
- `controller/`
  - The Pk-IOTA controller (Go). It reads issued and revoked certificates
    from the ledger (IOTA EVM contract or IOTA Move package) and keeps
    `thumbprint_table` (and `sender_cert_table`) of every switch in sync over
    P4Runtime with mutual TLS. It serves a web GUI derived from the
    UniboSecurityResearch p4runtime-go-client controller.
    See [controller/README.md](controller/README.md).
- `IOTA_src/`
  - `evm/`: `PkIotaRegistry` Solidity contract (owner-only, final revocation,
    events) with Foundry tests.
  - `move/pkiota/`: `pkiota::registry` Move package for IOTA (Rebased L1),
    with unit tests.
  - `admin/`: administrator scripts (deploy, issue, revoke) that log raw
    timestamps, and testnet funding.
  - `mqtt/`, `smart_contracts/`: the original Stardust/Shimmer code (legacy:
    no longer runnable, see [IOTA_src/README.md](IOTA_src/README.md)).
- `testbeds/`
  - `p4src/`: the fail-closed P4 programs `extraction_v2` (stateful receiver
    check, RCE) and `sender_check_v2` (mutual certificate check, MCE).
  - `p4tests/`: packet-level security tests of all P4 variants.
  - `pkiota_e2e/`: the end-to-end Kathara lab (ledger, controller, switch,
    OPC UA client/server/adversary). See
    [testbeds/pkiota_e2e/README.md](testbeds/pkiota_e2e/README.md).
  - The overhead labs, images and analyzers
    ([testbeds/README.md](testbeds/README.md)).
- `formal_verification/pk-iota/`
  - Tamarin models (Pk-IOTA with revocation, fail-open/fail-closed/sender
    variants, GDS bootstrap) and `run_proofs.sh`.
    See [formal_verification/pk-iota/README.md](formal_verification/pk-iota/README.md).
- `tests/`
  - Result artifacts in `TESTBEDS/`: unit and P4 security tests, end-to-end
    and testnet runs, interoperability, scalability, throughput and overhead
    campaigns (summaries only, without packet captures).
- `utils/`
  - Legacy helper scripts.

### Testbeds currently maintained
- `testbeds/pkiota_e2e`
  - Full chain: ledger (anvil / iota-localnet / public testnets), controller
    with GUI, P4 switch, OPC UA endpoints and adversary. Covers security
    scenarios, revocation, expiry, restarts and propagation delays.
- `testbeds/Maynard`
  - Replay-based benchmark using host-split PCAP traces (OPC UA on TCP/8666).
- `testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4`
  - MOTRA reproduction in Kathara with one P4 switch per subnet.
- `testbeds/ot-security-testbed/kathara-otsec-p4`
  - OT Security testbed reproduction in Kathara (single L2 domain + one P4 switch).
- `testbeds/1client_1server`
  - Synthetic OPC UA scenario for controlled certificate-size overhead sweeps.

### P4 variants
| Variant | Check | Notes |
| --- | --- | --- |
| `ip_forward`, `opcua_forward` | none | baselines |
| `extraction` (v1) | receiver thumbprint | fail-open: an OPN that is not fully parsed in one segment, on a port other than 4840, with IP options, VLAN, IPv6 ... is forwarded unchecked (reproduced in `testbeds/p4tests` and `pkiota_e2e` E10) |
| `extraction_v2` | receiver thumbprint | fail-closed, any port, VLAN/IPv6/IP options, per-flow tracking of split OPNs |
| `sender_check` | receiver thumbprint + sender certificate | also blocks rogue OPNs before they reach an endpoint; the certificate (≤ 2047 B) must fit in one segment |

## Main Documentation
- Testbeds overview and execution guide:
  - [testbeds/README.md](testbeds/README.md)
- Controller: [controller/README.md](controller/README.md)
- Ledger code and administrator scripts: [IOTA_src/README.md](IOTA_src/README.md)
- End-to-end lab: [testbeds/pkiota_e2e/README.md](testbeds/pkiota_e2e/README.md)
- Formal analysis: [formal_verification/pk-iota/README.md](formal_verification/pk-iota/README.md)

## Reproducibility Workflow (High Level)
1. Build or pull required Docker images for the selected lab
   (`testbeds/images/*`, including `pkiota-controller` and `pkiota-ledger`).
2. Unit tests: `controller` (`go test -race ./...`), `IOTA_src/evm`
   (`forge test`), `IOTA_src/move/pkiota` (`iota move test`), analyzers
   (`pytest tests/`), P4 security tests (`testbeds/p4tests`).
3. End-to-end: `testbeds/pkiota_e2e/run_matrix.sh`.
4. Overhead: paired measurements with the per-testbed runners or
   `testbeds/run.sh`, then the analyzers (`per_run.csv`, `summary.csv`,
   `report.md`).
5. Formal: `formal_verification/pk-iota/run_proofs.sh`.
6. Outputs go under `tests/TESTBEDS`.

## Prerequisites
- Docker
- Kathara
- Python 3
- `capinfos` (`wireshark-common`)
- Optional (formal verification): `tamarin-prover`, `maude`
- Optional (controller development): Go ≥ 1.24

## Security and Data Notes
- This repository contains demo/lab material, including sample certificates/keys and test credentials in some subdirectories.
- Do not reuse these assets in production environments.
- Before publishing derivatives, verify your branch does not contain sensitive runtime artifacts.

## How To Cite
If you use this repository, please cite our paper!

### Paper (preprint)
```bibtex
@article{rinieri2025pkiota,
  title   = {Pk-IOTA: Blockchain empowered Programmable Data Plane to secure OPC UA communications in Industry 4.0},
  author  = {Rinieri, Lorenzo and Gori, Giacomo and Melis, Andrea and Girau, Roberto and Prandini, Marco and Callegati, Franco},
  journal = {arXiv preprint arXiv:2511.10248},
  year    = {2025},
  url     = {https://arxiv.org/abs/2511.10248}
}
```
# Testbeds Guide

This document explains the available testbeds, required images, and the exact commands to run overhead measurements locally.

## Available Testbeds
- `Maynard`
  - Replay-based campaign on host-split PCAP traces.
  - Main traffic focus: OPC UA over TCP/8666.
- `MOTRA` (`motra/simple-water-treatment-plant/kathara-single-dev-p4`)
  - Industrial water-treatment scenario reproduced in Kathara.
  - One P4 switch per subnet.
  - Main traffic focus: OPC UA over TCP/4840.
- `OTSEC` (`ot-security-testbed/kathara-otsec-p4`)
  - OT security scenario reproduced in Kathara.
  - Single L2 domain with one P4 switch.
  - Main traffic focus: OPC UA over TCP/4840.
- `1client_1server`
  - Controlled client/server setup for certificate-size overhead sweeps.
- `pkiota_e2e`
  - End-to-end lab with the controller, the ledgers and the attacks
    (`pkiota_e2e/`); not part of the overhead campaigns below.

## P4 Variants Measured
Every campaign compares the same traffic through these switch programs:

| Variant | Program | Thumbprints | Notes |
| --- | --- | --- | --- |
| `ip_forward` | `<lab>/s1/ip_forward.p4` | - | L2/L3 forwarding baseline |
| `opcua_forward` | `<lab>/s1/forward.p4` | - | parses the OPC UA header only |
| `extraction` | `<lab>/s1/opcua_extraction.p4` | `thumbprint_table` | the original receiver check ("v1"). Fail-open: an OPN not parsed up to the thumbprint (split over TCP segments, other port, IP options, VLAN, IPv6 ...) is forwarded unchecked |
| `extraction_v2` | `p4src/pkiota_v2_core.p4` | `thumbprint_table` | fail-closed receiver check with per-flow TCP state; checks OPNs split over segments ([p4src/README.md](p4src/README.md)) |
| `sender_check` | `p4src/pkiota_v2_core.p4` (`SENDER_CHECK`) | `thumbprint_table` + `sender_cert_table` | `extraction_v2` plus an exact match of the SenderCertificate, which must be in one TCP segment |

`--variant all` (the default) runs the five; `v1` runs the original three
(`ip_forward opcua_forward extraction`), `v2` the two new ones, and a comma
separated list any subset. `set_p4_variant.sh` (Maynard: its runner) copies the
selected program to `active.p4`; the v2 variants are produced with
`p4src/flatten.sh`.

The runners program the tables with `pkiota_table_commands.py` (thumbprints:
SHA-1 of the DER certificates; `sender_cert_table`: the certificate bytes,
"ladder" key of `p4src/README.md`) and read the entry counts back with
`table_num_entries`: `simple_switch_CLI` exits 0 even when a `table_add` is
rejected, so a run whose tables do not hold exactly the expected entries
fails. The commands and the verification are kept in each run directory
(`*thumbprints.commands`, `*thumbprints.log` / `table_verify.log`).

Lab-specific notes:
- **Maynard** replays traces without TCP SYN: for the v2 variants the runner
  sets `pkiota_flow_policy` to `allow_untracked=1` (otherwise the fail-closed
  programs drop the payload of flows they did not see start; an OPN at the
  start of a segment then opens the per-flow tracking). The SenderCertificates
  for `sender_check` are extracted from the OPNs of the traces (all of them
  are in one segment).
- **MOTRA** clients open their channels at boot: the runner reads the
  certificates baked into the images (`/pki/*.pem` of the server images) and
  puts the thumbprints (and, for `sender_check`, the sender entries) in the
  switches' `commands.txt`, so the tables are complete before the first OPN;
  after boot it programs and verifies them again from the running containers.
- **cert-size at MTU 1500**: the OPN of 3072- and 4096-bit certificates spans
  two TCP segments. `extraction` forwards it unchecked (bypass), `extraction_v2`
  checks it, and `sender_check` cannot match a certificate that is not in one
  segment: those runs are skipped (`not_applicable=` in `metadata.env`, listed
  in `report.md`).

## Shared Tooling in `testbeds/`
- `run.sh`
  - All-in-one orchestrator for local campaigns.
  - It checks required images from each `lab.conf`; use `--build-motra` and `--build-otsec` when local secure wrapper images are missing.
- `lib_host_load.sh`
  - Host load of every capture unit (`host_load.txt`) and the optional idle-host
    gate of `run.sh --host-idle-max-busy` (see Deploying, point 6).
- `publish_multiarch_images.sh`
  - Builds and pushes multi-arch images (`amd64`, `arm64`).
- `set_lab_images.sh`
  - Rewrites `lab.conf` image tags for lab portability.
- `images/`
  - Canonical Dockerfiles used by testbeds.

## Dockerfiles in `testbeds/images`
- `tcpreplay/`: minimal replay host image for Maynard.
- `asyncua/`: minimal OPC UA host image for deterministic baseline tests.
- `pkiota-controller/`: `loriringhio97/pkiota-controller:v1`, the Pk-IOTA
  controller with its web GUI (build context: repository root).
- `pkiota-ledger/`: `loriringhio97/pkiota-ledger:v1`, local ledgers (anvil,
  iota-localnet) with the administrator tools (build context: repository root;
  multi-arch as far as `ghcr.io/foundry-rs/foundry:stable` and
  `iotaledger/iota-tools` are).

Both use a `Dockerfile.dockerignore` next to their Dockerfile. Build them
locally with `docker build -f testbeds/images/<name>/Dockerfile -t <tag> .` from
the repository root, or with `publish_multiarch_images.sh --with-pkiota`
(add `--no-push` to build without pushing).

Use `asyncua` for lean, reproducible performance runs.

## Prerequisites
- Docker (with `buildx` for `publish_multiarch_images.sh`)
- Kathara — use the **VDE** network plugin (`kathara/katharanp_vde`) so the
  collision domains pass jumbo frames (see "Deploying on a New Server" below)
- Python 3
- `openssl` (certificate generation in every testbed)
- `capinfos` (`wireshark-common`) — packet counting in the analyzers
- `sqlite3` — only needed inside the OTSEC OpenPLC image (already installed
  there); not required on the host
- Only for the formal verification step (`run.sh` without `--skip-formal`):
  `tamarin-prover` and a compatible `maude` (2.7.1, 3.0, 3.1, 3.2.1, 3.2.2, 3.3,
  3.3.1, 3.4, 3.5 — NOT 3.2). `run.sh` requires these only when the formal step
  is enabled.

## Deploying on a New Server (read before running campaigns)
1. **Jumbo frames.** With MTU 9000 every OPN (certificate included) is in one
   TCP segment. Without jumbo frames sessions still work, but the OPN of a
   certificate larger than ~1.3 KB is split over segments: `extraction` (v1,
   no reassembly) then forwards it WITHOUT any check — a bypass, not a stall —,
   `extraction_v2` still checks it, and `sender_check` cannot match it. The
   campaigns that set MTU 9000 therefore need it end-to-end: container MTU
   alone is not enough, the Kathara collision-domain fabric must pass jumbo
   frames (the VDE network plugin does; the Linux-bridge plugin typically drops
   them). The cert-size runner verifies the jumbo path with a DF ping and fails
   fast with a diagnostic; the `short` profile also measures MTU 1500.
2. **Locally-built images.** MOTRA (`*:kathara-net`) and OTSEC
   (`telegraf:kathara-net`, `ot-*:kathara-net`) images are NOT pullable: run
   `./build_kathara_images.sh` in each lab on the target machine (OTSEC also
   requires `certificates/create-certs.sh` FIRST — certs are baked into the
   images; regenerating certs without rebuilding desynchronizes the P4
   thumbprint table from the wire).
   Kathara keeps the image ENTRYPOINT as PID1 (it only overrides the CMD): the
   OTSEC wrappers therefore reset it (`ENTRYPOINT []`) and services are
   launched by the `.startup` scripts after network configuration. If openplc/
   telegraf/industrial_process containers show `Exited (1)` right after
   lstart, you are running wrapper images built BEFORE this fix — rebuild.
3. **Measurement switches run with `--log-level off`.** The default level of
   `simple_switch` is `trace`: every per-packet debug message is formatted even
   without a log file or console, and that dominates the per-packet latency,
   growing with the number of parser states and tables of the program. On an
   idle switch: `extraction` 0.37 ms → 0.21 ms, `extraction_v2` 1.10 ms →
   0.33 ms (`tests/TESTBEDS/bmv2_logging_bench_20261028`). Campaigns before
   2026-10-28 ran at the default level; run metadata records it
   (`switch_log_level=`). Never add `--log-console` either.
4. **Smoke first.** Validate with `./testbeds/run.sh --profile smoke` before
   the multi-hour main profile; smoke enables `--fail-on-quality`.
   `--profile short` (3 runs x 1200 s for MOTRA/OTSEC; Maynard 3 real-time
   replays of the first 1200 s of the traces, `--replay-window 1200`, i.e. the
   first OPN round, with `tcpreplay --limit` so every run has the same
   ingress; cert-size N=5 at MTU 1500 and 9000) is the reduced campaign for the
   five variants. Run metadata records the `kathara/p4`
   image digest (`p4_image=`).
5. **Failures are isolated.** Runners record failed runs in
   `<out-dir>/failed_runs.txt` and continue; `run.sh` runs all requested
   campaigns and reports `COMPLETED WITH FAILURES` at the end.
6. **Other jobs on the host bias the latency.** On a shared server, other
   jobs that keep 10-60 % of the CPUs busy moved MOTRA `ip_forward` from
   0.17 ms to 0.27-0.31 ms, and the run-to-run spread grew several times
   (November 2026). Every capture unit records the CPU % busy outside the
   Kathara containers in `host_load.txt` (one sample a minute, every 10 s for
   cert-size, plus one at the end). With `--host-idle-max-busy PCT` (e.g. 3),
   every unit waits for 5 minutes in a row at or below PCT % (1 minute right
   after a unit measured on an idle host) and is measured again when more than
   2 % of its samples were above it (`HOST_IDLE_MINUTES`,
   `HOST_LOAD_MAX_OVER_PCT`, `HOST_IDLE_RETRIES` in the environment change
   these values). A unit still loaded after 10 attempts goes to
   `failed_runs.txt`.

## Further experiments

| Experiment | Runner | What it measures |
| --- | --- | --- |
| Packet-level robustness (P1) | `p4tests/run_p4_security_tests.sh` | 65 crafted cases x 4 checking data planes: bypasses, segmentation, policies, quota and release of flow slots, anti-spoofing |
| Throughput and session churn (T1) | `p4tests/run_throughput.sh` | delivered fraction and latency of complete OPC UA connections at 100-16000 packets/s, per data plane |
| Interoperability (I1) | `interop/run_interop.sh` | asyncua, open62541 and UA-.NET (OPC PLC) clients and servers through FWD, RCE and MCE: trusted sessions with three security policies, rogue server, rogue client |
| End to end (E2E, S1) | `pkiota_e2e/run_pkiota_e2e.sh` | attacks, revocation, expiry, admin rotation, certificate policy, SYN floods, restarts, GUI, propagation, trust-set scalability (`--scale`) |
| Resources (Q3) | `analyze_resources.py` | CPU and memory per device, from the `containers.txt` files of every run |
| Paper tables and figures | `paper_tables.py`, `paper_figures.py` | LaTeX tables and PDF figures from the campaign summaries |

Images of the interoperability test: `images/open62541` (open62541 v1.5.10, `pkiota_ua_c`)
and `images/opc-plc` (Microsoft OPC PLC, UA-.NET Standard, with network tools), both with
base images pinned by digest.

## Default Results Path
When using `run.sh` without `--results-dir`, outputs are written to:
- `tests/TESTBEDS`

---

## 1) Maynard
```bash
cd testbeds/Maynard
./run_maynard_overhead.sh \
  --runs 10 \
  --variant all \
  --start-timeout 300 \
  --timeout 21600 \
  --out-dir ../../tests/TESTBEDS/maynard_overhead_main

python3 ./analyze_maynard_overhead.py \
  --input-dir ../../tests/TESTBEDS/maynard_overhead_main \
  --output-dir ../../tests/TESTBEDS/maynard_overhead_main \
  --require-same-ingress
```

## 2) MOTRA

Build secure wrapper images first:
```bash
cd testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4
./build_kathara_images.sh
```

Run and analyze:
```bash
./run_motra_overhead.sh \
  --runs 3 \
  --variant all \
  --duration-sec 14400 \
  --warmup-sec 30 \
  --out-dir ../../../../tests/TESTBEDS/motra_overhead_main

python3 ./analyze_motra_overhead.py \
  --input-dir ../../../../tests/TESTBEDS/motra_overhead_main \
  --output-dir ../../../../tests/TESTBEDS/motra_overhead_main \
  --require-extraction-opn-cert --skip-start-sec 1
```

M1, the lab with the Pk-IOTA controller managing the four switches:
`./run_motra_controller.sh --variant sender_check_v2 --ledger evm --prop 100`
(see the lab README).

## 3) OTSEC
Detailed lab-specific notes are available here:
- [ot-security-testbed/kathara-otsec-p4/README.md](ot-security-testbed/kathara-otsec-p4/README.md)

Quick commands:
```bash
cd testbeds/ot-security-testbed/certificates
./create-certs.sh

cd ../kathara-otsec-p4
./build_kathara_images.sh

./run_otsec_overhead.sh \
  --runs 3 \
  --variant all \
  --duration-sec 14400 \
  --warmup-sec 30 \
  --stimulate \
  --diagnostics on-failure \
  --out-dir ../../../tests/TESTBEDS/otsec_overhead_main

python3 ./analyze_otsec_overhead.py \
  --input-dir ../../../tests/TESTBEDS/otsec_overhead_main \
  --output-dir ../../../tests/TESTBEDS/otsec_overhead_main \
  --require-extraction-opn-cert
```

## 4) 1client_1server Certificate-Size Sweep
```bash
cd testbeds/1client_1server
./run_cert_size_overhead.sh \
  --runs 3 \
  --variant all \
  --key-bits-list 1024,2048,3072,4096 \
  --sessions 30 \
  --session-timeout 60 \
  --warmup-sec 20 \
  --mtu 9000 \
  --out-dir ../../tests/TESTBEDS/cert_size_overhead_main

python3 ./analyze_cert_size_overhead.py \
  --input-dir ../../tests/TESTBEDS/cert_size_overhead_main \
  --output-dir ../../tests/TESTBEDS/cert_size_overhead_main \
  --require-extraction-opn-cert
```

## 5) Formal verification (Tamarin)
Requires `tamarin-prover` and a compatible `maude` (see Prerequisites). `run.sh`
runs these as its last step; to reproduce them standalone:
```bash
cd formal_verification/pk-iota
./run_proofs.sh                 # all configurations -> results/summary.csv
./run_proofs.sh baseline gds    # only some configurations
```
`pk-iota.spthy` is a single theory whose switch rule is selected with Tamarin
flags (see its README for the configurations); `gds.spthy` models the
conventional GDS bootstrap. The script fails
if a lemma is left incomplete (e.g. timeout) or any result differs from
`expected_results.csv`. See
[formal_verification/pk-iota/README.md](../formal_verification/pk-iota/README.md)
for the model, its assumptions and the expected results. `run.sh --skip-formal`
skips this step, and `run.sh` only requires `tamarin-prover`/`maude` when the
step is enabled.

---

## One-Command Execution (All Testbeds)
```bash
./testbeds/run.sh --root "$PWD" --profile main --tag main
```

Smoke run:
```bash
./testbeds/run.sh --root "$PWD" --profile smoke --tag smoke
```

Reduced campaign of the five variants (no formal step):
```bash
./testbeds/run.sh --root "$PWD" --profile short --tag short --skip-formal
```

On a shared host, measure only while it is idle:
```bash
./testbeds/run.sh --root "$PWD" --profile main --tag main --host-idle-max-busy 3
```

Only some variants or testbeds, e.g. the v2 programs on cert-size:
```bash
./testbeds/run.sh --profile short --variants v2 --skip-maynard --skip-motra --skip-otsec --skip-formal
```

Enable local image builds only when needed:
```bash
./testbeds/run.sh --root "$PWD" --profile smoke --build-motra --build-otsec
```

## Optional: Publish Multi-Arch Images
```bash
docker login
./testbeds/publish_multiarch_images.sh --root "$PWD" --dockerhub-user <user> --tag v1
```

Image tags are explicit. Docker Hub does not automatically create `latest` when you push `v1`, so the runners and lab files use versioned tags such as `loriringhio97/tcpreplay:v1` and `loriringhio97/asyncua:v1`.

The publish script now skips already published tags by default and does not build base images unless explicitly requested:
```bash
./testbeds/publish_multiarch_images.sh --root "$PWD" --dockerhub-user <user> --tag v1 --with-base --with-otsec-base --with-motra-base
```

The Pk-IOTA controller and ledger images (end-to-end lab) are opt-in too;
`--no-push` builds without pushing:
```bash
./testbeds/publish_multiarch_images.sh --root "$PWD" --dockerhub-user <user> --tag v1 \
  --with-pkiota --skip-otsec-wrappers --skip-motra-wrappers --no-push
```

The MOTRA OPC UA server bases (`motra-plc-server`, `motra-levelsensor-server`,
`motra-valve-server`) are the node-opcua server images of motra-images;
`build_kathara_images.sh` replaces their `server.js` with `opcua_server.js`
(testbed PKI, trusted client certificate), see the MOTRA lab README.

Then rewrite `lab.conf` references:
```bash
./testbeds/set_lab_images.sh --root "$PWD" --dockerhub-user <user> --tag v1 --include-motra --include-otsec
```

# SWaT Single-Dev on Kathara with 4 P4 switches

This lab reproduces the Docker Compose topology in:
`simple-water-treatment-plant/single-dev/compose.yml`

Each Compose network is mapped to one P4 switch:
- `it-net` -> `s_it`
- `plc-net` -> `s_plc`
- `ot-net` -> `s_ot`
- `levelsensor-net` -> `s_lsensor`

## Topology mapping

Services (Kathara device -> Compose service):
- `headunit_dashboard` -> `headunit-dashboard`
- `plc_server` -> `plc-server`
- `plc_historian` -> `plc-historian`
- `plc_logic` -> `plc-logic`
- `levelsensor_server` -> `levelsensor-server`
- `water_tank_simulation` -> `water-tank-simulation`
- `valve_server` -> `valve-server`

## IP plan

- it-net: `10.10.10.0/24`
  - headunit_dashboard: `10.10.10.11`
  - plc_server(eth0): `10.10.10.12`
- plc-net: `10.10.20.0/24`
  - plc_server(eth1): `10.10.20.11`
  - plc_historian: `10.10.20.12`
  - plc_logic(eth0): `10.10.20.13`
- ot-net: `10.10.30.0/24`
  - plc_logic(eth1): `10.10.30.11`
  - levelsensor_server(eth0): `10.10.30.12`
  - valve_server: `10.10.30.13`
- levelsensor-net: `10.10.40.0/24`
  - levelsensor_server(eth1): `10.10.40.11`
  - water_tank_simulation: `10.10.40.12`

## P4 variants

The switches compile `active.p4`.
Use:

```bash
./set_p4_variant.sh forward
# or
./set_p4_variant.sh extraction
```

## Run

```bash
cd testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4
./build_kathara_images.sh
kathara lstart --noterminals
```

Startup behavior:
- Endpoint images are secure wrappers (`*:kathara-net`) built from the original MOTRA images with `iproute2`, patched app files, and a shared OPC UA PKI.
- Compose-equivalent and OPC UA security environment variables are set in `lab.conf` via `device[env]`.
- The wrappers start nothing (`ENTRYPOINT []`, `CMD ["/bin/bash"]`; Kathara replaces only the CMD): every `.startup` launches its application through `/start_app.sh`, which the runners re-invoke to force new OpenSecureChannel handshakes.

OPC UA security (Basic256Sha256 / SignAndEncrypt):
- `build_kathara_images.sh` creates one client and one server application instance certificate (self-signed RSA 2048, `CA:FALSE`, URI SAN): `urn:example.org:FreeOpcUa:opcua-asyncio` (the application URI of the asyncua clients) and `urn:motra:opcua-server`. A rebuild makes new certificates; the runners read them from the containers.
- The servers are the MOTRA node-opcua servers with `opcua_server.js` as `server.js`: it uses `/pki/server-cert.pem` (the certificate the clients encrypt to and the P4 tables hold) and trusts `/pki/client-cert.pem`.
- Before 2026-10-29 the server `.startup` files ran a Python server that is not in the images (`poetry: not found`), so the image's own node-opcua server answered with a self-generated certificate and every channel failed (`BadTcpInternalError ... Invalid packet signature`, also with `ip_forward`): the MOTRA campaigns until then measured only failed handshakes and were deleted.

Stop:

```bash
kathara lclean
```

## Overhead benchmark

Collect comparable runs (`ip_forward`, `opcua_forward`, then `extraction`):

```bash
./run_motra_overhead.sh --runs 3 --variant all --duration-sec 3600 --warmup-sec 30 --out-dir ./overhead_runs_main
```

Analyze:

```bash
python3 ./analyze_motra_overhead.py --input-dir ./overhead_runs_main --require-extraction-opn-cert
```

Recommended campaign:
- Smoke: `--runs 1 --duration-sec 120`
- Main: `--runs 3 --duration-sec 3600`
- Extended (paper appendix): `--runs 5+` with longer duration if needed

## Pk-IOTA controller (M1)

`run_motra_controller.sh` runs a copy of this lab (the lab itself is not
changed) with the Pk-IOTA controller and a local ledger on a management
network: the four switches run `simple_switch_grpc` and get pipeline,
forwarding entries and Pk-IOTA tables from the controller only. Scenarios
(empty ledger, issue, switch restart, revocation) count per switch the
OpenSecureChannel requests and responses that cross it; `--prop N` measures
the time from the ledger submission to the entry on each switch
(`propagation.csv`, `propagation_summary.md`).

```bash
./run_motra_controller.sh --variant sender_check_v2 --ledger evm --prop 100
```

## Quick connectivity checks

Inside the lab directory:

```bash
kathara exec headunit_dashboard ping -c 3 10.10.10.12
kathara exec plc_historian ping -c 3 10.10.20.13
kathara exec plc_logic ping -c 3 10.10.30.13
kathara exec water_tank_simulation ping -c 3 10.10.40.11
```

## Notes

- This is a network-level reproduction of the Compose topology with one P4 switch per original Docker network.
- Switch commands program L2 forwarding (`dmac_forward`); extraction runs also program allowed OPC UA receiver thumbprints.

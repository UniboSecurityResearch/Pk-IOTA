# Pk-IOTA controller

The controller keeps the `thumbprint_table` of every Pk-IOTA P4 switch equal to
the set of certificates issued, and not revoked or expired, on the IOTA ledger.
It also serves a web GUI. With the `sender_check` program it fills
`sender_cert_table` too.

```
 administrator ──tx──► ledger (PkIotaRegistry on IOTA EVM / pkiota::registry on IOTA L1)
                          │  CertIssued(id, der, notAfter) / CertRevoked(id)
                          ▼
                 pkiota-controller ──P4Runtime (mutual TLS)──► switches
                          │
                          └── web GUI + JSON API (:3333)
```

- **Ledger.** It backfills from the origin (the deployment block, or the
  first event), then polls.
  - `evm`: `eth_getLogs` on the contract, with optional confirmations and an
    optional check of the transaction sender. It follows the ownership of
    the contract: after an `OwnershipTransferred` log, certificate events
    must come from the new owner (the contract enforces the same rule).
  - `move`: `iotax_queryEvents` on the module, with a cursor. Events must come
    from the configured registry and the administrator address. With
    `admin_cap` set, an event of another address is accepted when its
    transaction used that AdminCap: the capability was transferred, and that
    address is the administrator from then on.
  - An administrator rotation is therefore followed without reconfiguring
    the controller (`IOTA_src/admin/{evm,move}_transfer_admin.sh`); a multisig
    address (native on IOTA, a Safe on EVM) can hold the role.
  - `file`: JSON lines, for tests.
- **Trusted set.** A certificate is trusted from the issuance event until it
  is revoked, or until the earlier of its own `notAfter` and the `notAfter`
  stored on the ledger.
  - The thumbprint is the SHA-1 of the DER bytes, recomputed by the
    controller. It is never taken from the event.
  - The registry key must be the SHA-256 of the DER. Malformed certificates
    are rejected.
  - `cert_policy`: certificates with a weak key or signature are listed as
    rejected and never installed. Defaults, the requirements of the OPC UA
    RSA security policies that are not deprecated: RSA keys of 2048 to 4096
    bits, ECDSA keys of at least 256 bits, no SHA-1 (or MD5) signatures.
  - Revocation is final.
- **Switches.** The controller connects to `simple_switch_grpc`.
  - `pipeline: push` installs the JSON and P4Info (switch started with
    `--no-p4`). `pipeline: attach` uses the program already loaded.
  - With `push`, the program is not reloaded when the switch already runs
    the same one: the controller compares the pipeline cookie, a hash of the
    JSON and the P4Info. A restarted controller therefore leaves the tables
    and the flow registers of `extraction_v2` untouched, and open channels
    survive.
  - It then installs the static entries of a `simple_switch_CLI` file
    (`commands`: `dmac_forward` ...) and the default actions of
    `pkiota_policy` (`allow_none`, `allow_sign`), `pkiota_flow_policy`
    (`allow_untracked`) and, if set, `pkiota_flow_limits` (`src_quota`), and
    the entries of `legacy_src` / `legacy_dst` (`legacy_endpoints`).
    `thumbprint_table` lines in that file are ignored: thumbprints come only
    from the ledger.
  - It reconciles after every ledger change, at every expiry and every
    `resync`. A reconciliation reads the table back, inserts what is missing
    and deletes what is not trusted, including entries written behind its
    back.
  - A restarted switch is reprogrammed when it reconnects.
- **GUI.** Pages, style and assets come from the controller GUI of the
  [UniboSecurityResearch p4runtime-go-client](https://github.com/UniboSecurityResearch/p4runtime-go-client),
  in its KatharaP4AAS version, extended to several switches.
  - `/`: switches, every table with its entries, add and delete for the
    non-managed tables, and the `pkiota_events` counters.
  - `/pkiota`: ledger status, certificates with their status and the time
    they were installed on and removed from each switch, and the event log.
  - `/topology`.
  - Basic authentication (`gui.user`, `gui.password[_file]`) and a form
    token protect the changes. `read_only: true` disables them.
- **JSON API.**
  - Controller: `/api/state`, `/api/certs`, `/api/switches`, `/api/ledger`,
    `/api/events`, `/api/tables?switch=s1`.
  - Endpoints of the original GUI: `/getRules?switch=`, `/getCounters?switch=`,
    `/getTopologyData`.
- **Events log** (`events_log`): one JSON line per ledger event, table
  change and switch state change, each with its timestamp. The propagation
  measurements of `testbeds/pkiota_e2e` are computed from it.

The P4Runtime part follows the P4ICS controller (same authors): the
`internal/p4rt` package and `pki.sh` come from it. The P4Runtime client is
the UniboSecurityResearch fork of p4runtime-go-client, at the commit P4ICS
uses.

## Configuration

```yaml
name: ctl
gui:
  listen: 0.0.0.0:3333
  user: admin
  password_file: /shared/pkiota/gui-password
  topology: /etc/pkiota/topology.json   # optional, format of the original GUI
tls:                                     # optional: P4Runtime with mutual TLS
  ca: /shared/pkiota/pki/ca.pem
  cert: /shared/pkiota/pki/ctl.pem
  key: /shared/pkiota/pki/ctl-key.pem
ledger:
  backend: evm                           # evm | move | file
  poll: 500ms
  evm:
    rpc: http://100.0.1.20:8545
    contract_file: /shared/pkiota/evm.contract   # or contract: 0x...
    start_block: 0
    confirmations: 0
    admin: 0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266   # optional
  # move:
  #   rpc: http://100.0.1.20:9000
  #   package_file: /shared/pkiota/move.package
  #   registry_file: /shared/pkiota/move.registry
  #   admin: 0x...
  #   admin_cap: 0x...    # optional: follow the holder of this AdminCap
policy:                                  # defaults of pkiota_policy / pkiota_flow_policy
  allow_none: true        # SecurityPolicy None OPNs (GetEndpoints)
  allow_sign: false       # Sign-mode OPNs (no receiver thumbprint)
  allow_untracked: false  # payload of flows whose SYN the switch did not see
  src_quota: 1024         # flow slots per source address (0: program default)
  legacy_endpoints:       # devices that cannot use Sign&Encrypt
    - {address: 10.0.0.9, allow_none: true, allow_sign: false}
cert_policy:              # defaults shown; disabled: true accepts any certificate
  min_rsa_bits: 2048
  max_rsa_bits: 4096
  min_ec_bits: 256
  allow_sha1: false
resync: 10s
events_log: /shared/pkiota/ctl_events.jsonl
switches:
  - name: s1
    address: 100.0.1.1:50051
    device_id: 1
    pipeline: push
    json: /shared/pkiota/pipeline/s1.json
    p4info: /shared/pkiota/pipeline/s1.p4info.txtpb
    commands: /shared/pkiota/pipeline/s1.commands.txt
```

`pkiota-controller -config ctl.yml [-check] [-v]`

## Build and test

```bash
cd controller && go test -race ./...     # unit tests, fake P4Runtime switch
docker build -f testbeds/images/pkiota-controller/Dockerfile \
    -t loriringhio97/pkiota-controller:v1 .      # from the repository root
```

The Kathara lab `testbeds/pkiota_e2e` deploys the controller with a switch,
OPC UA endpoints, an adversary host and local ledgers. Its GUI is published
on the host at `http://localhost:3333`. On a remote server, use
`ssh -L 3333:localhost:3333 ...`. The user is `admin` and the password is in
`testbeds/pkiota_e2e/shared/pkiota/gui-password`.

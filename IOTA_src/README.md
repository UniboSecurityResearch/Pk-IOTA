# Pk-IOTA ledger side (`IOTA_src/`)

The administrator anchors the trusted OPC UA application instance certificates
on IOTA. The Pk-IOTA controller follows the ledger and programs the P4
switches. Two ledger back ends are maintained:

| Directory | Back end | Status |
| --- | --- | --- |
| `evm/` | **L2**: Solidity registry `PkIotaRegistry` for IOTA EVM (or any EVM chain), Foundry project | maintained |
| `move/pkiota/` | **L1**: Move package `pkiota::registry` for IOTA (Rebased) | maintained |
| `admin/` | Administrator scripts (deploy/publish, issue, revoke) with raw timing logs, local smoke test | maintained |
| `mqtt/` | L1 on Stardust/Shimmer (iota-sdk 1.x, tagged data + MQTT) | **legacy**, not runnable |
| `smart_contracts/` | Old `OCSP_*.sol` contract (Solidity 0.4.25) and its React front end | **legacy**, insecure |

## Identifiers

- **Certificates are published in DER.** The admin scripts also accept PEM
  files and convert them.
- **On-chain id:** `sha256(DER)` (`bytes32` on EVM, `vector<u8>` key on Move).
  It is SHA-256 because the EVM has a SHA-256 precompile and Move has
  `std::hash::sha2_256`, and neither offers SHA-1.
- **Switch key:** the OPC UA thumbprint `SHA-1(DER)`, matched by the P4
  `thumbprint_table`. The controller **recomputes it from the DER in the
  event**. It must never hash PEM or text forms: for `mqtt/cert.pem`,
  SHA-1(PEM) differs from the thumbprint.
- **Revocation is final.** Issuing the same DER again fails. A renewed
  certificate is a new certificate.
- **`notAfter` is checked only at issue time** (it must be in the future). The
  controller removes the entry when it expires.

## L2: `evm/` (PkIotaRegistry)

```solidity
// two-step ownership: owner, pendingOwner, transferOwnership, acceptOwnership
function issue(bytes calldata der, uint64 notAfter) external onlyOwner;  // id = sha256(der)
function revoke(bytes32 id) external onlyOwner;                          // only if active
function activeIds() external view returns (bytes32[] memory);           // issued, not revoked
function certificate(bytes32 id) external view returns (bytes memory der, uint64 notAfter, uint8 status); // 0 none, 1 active, 2 revoked
event CertIssued(bytes32 indexed id, bytes der, uint64 notAfter);
event CertRevoked(bytes32 indexed id);
```

**`issue` reverts with:**
- `EmptyCertificate`
- `AlreadyExpired` (`notAfter <= block.timestamp`)
- `AlreadyActive`
- `AlreadyRevoked`

**Other errors:** `revoke` reverts with `NotActive`; any write by a
non-owner reverts with `NotOwner`.

**Compiler settings:** Solidity 0.8.24 with `evm_version = "paris"`. IOTA EVM
does not document support for the Shanghai/Cancun opcodes (PUSH0, MCOPY,
TSTORE), and the Paris target runs on any EVM chain.

**Tests:** Foundry, with no external library: the test file declares the
cheatcodes it uses.

```bash
cd IOTA_src/evm
docker run --rm --cpus 2 --memory 4g --user 0 -e HOME=/cache -v $CACHE/foundry-home:/cache \
  -v $PWD:/work -w /work --entrypoint forge ghcr.io/foundry-rs/foundry:stable test -vv --gas-report
```

**Results on 2026-10-27:** 17/17 tests passed, including a 256-run fuzz test,
the swap-and-pop consistency over 64 issues and 32 revocations, and checks on
owner-only access, ownership transfer, revocation finality and event encoding.

**Gas (execution, `--gas-report`):**

| Operation | Gas |
| --- | --- |
| `issue`, 1.7 KB DER | 1,379,101 |
| `issue`, 797 B DER (on anvil, including the 21k base and calldata) | 712,936 |
| `issue`, 1309 B DER (same) | 1,063,466 |
| `revoke` | 25.9k–47.0k |
| Deployment | 721,000 |

Full PEM/TXT strings are no longer stored: only DER.

## L1: `move/pkiota/` (pkiota::registry, IOTA Rebased)

```move
public struct AdminCap has key, store { id: UID }                     // minted to the publisher
public struct Registry has key { id: UID, certs: Table<vector<u8>, CertInfo> }  // shared at init
public struct CertInfo has store, copy, drop { der: vector<u8>, not_after_ms: u64, status: u8 }
public fun issue(_: &AdminCap, reg: &mut Registry, der: vector<u8>, not_after_ms: u64, clock: &Clock, ctx: &mut TxContext)
public fun revoke(_: &AdminCap, reg: &mut Registry, key: vector<u8>, ctx: &mut TxContext)   // key = sha2_256(der)
public fun certificate(reg: &Registry, key: vector<u8>): (vector<u8>, u64, u8)
public struct CertIssued has copy, drop { registry: ID, key: vector<u8>, der: vector<u8>, not_after_ms: u64 }
public struct CertRevoked has copy, drop { registry: ID, key: vector<u8> }
```

**Abort codes:**
1. `EEmptyCertificate`
2. `EAlreadyExpired`
3. `EAlreadyActive`
4. `EAlreadyRevoked`
5. `ENotActive`

Only the holder of the `AdminCap` can call `issue` or `revoke`. Another
address cannot even use the object as input: "Transaction was not signed by
the correct sender: Object … is owned by account address …".

**Tooling:** `iotaledger/iota-tools:v1.34.1-rc` (the `testnet` tag on
2026-10-27, digest
`sha256:414b9cc3b88a09832d4e619a2010f5920b24058a676e4efabffc725f6a22f480`).
The framework is an implicit dependency. The CLI fetches it with git on the
first build, so mount `$CACHE/move-home:/root/.move` to avoid re-cloning it in
every container.

```bash
cd IOTA_src/move/pkiota
docker run --rm --cpus 2 --memory 4g -v $CACHE/move-home:/root/.move -v $PWD:/work -w /work \
  --entrypoint iota iotaledger/iota-tools:v1.34.1-rc move test
```

**Results on 2026-10-27:** 10/10 tests passed (issue/revoke, unknown key,
AdminCap ownership, empty, expired, one millisecond ahead, duplicate,
revocation finality, revoke unknown/twice).

**Local network:** the `iota start` subcommand does not exist in this
version; use `iota-localnet`. The `iota` CLI also refuses to work with an env
that has no gRPC URL, so start the network with `--with-grpc`:

```bash
iota-localnet start --force-regenesis --with-faucet --with-grpc   # RPC :9000, gRPC :50051, faucet :9123
iota client --client.config /cfg/client.yaml -y envs              # creates the config and an address
iota client --client.config /cfg/client.yaml new-env --alias local --rpc http://127.0.0.1:9000 \
  --grpc http://127.0.0.1:50051 --faucet http://127.0.0.1:9123/v1/gas
iota client --client.config /cfg/client.yaml switch --env local
iota client --client.config /cfg/client.yaml faucet
```

## Administrator scripts: `admin/`

| Script | Runs in | Action |
| --- | --- | --- |
| `evm_deploy.sh` | foundry image | `forge create`. Writes `EVM_REGISTRY` and `EVM_DEPLOY_BLOCK` to `state/evm.env` |
| `evm_issue.sh <cert> <notAfter-unix-s>` | foundry image | `cast send issue(bytes,uint64)` |
| `evm_revoke.sh <cert\|0x<sha256>>` | foundry image | `cast send revoke(bytes32)` |
| `move_publish.sh` | iota-tools image | `iota client publish`. Writes `MOVE_PACKAGE_ID`, `MOVE_REGISTRY_ID` and `MOVE_ADMINCAP_ID` to `state/move.env` |
| `move_issue.sh <cert> <notAfter-unix-s>` | iota-tools image | `iota client call registry::issue` (the timestamp is converted to ms; Clock `0x6`) |
| `move_revoke.sh <cert\|0x<sha256>>` | iota-tools image | `iota client call registry::revoke` |
| `evm_transfer_admin.sh <new-key>` | foundry image | `transferOwnership(address)` then `acceptOwnership()` by the new key (administrator rotation) |
| `move_transfer_admin.sh <new-address>` | iota-tools image | `iota client transfer` of the AdminCap (administrator rotation) |
| `smoke_local_chains.sh [OUT]` | Docker host | Full smoke test on throwaway anvil and iota-localnet containers |

**Configuration.** Set it in the environment, in `admin/.env` (see
`.env.example`; `.env` is git-ignored) or in `$PKIOTA_ADMIN_ENV`. The deploy
and publish scripts write their state to `$PKIOTA_STATE_DIR` (default
`admin/state/`).

**Serial numbers.** The `sender_check_v2` data plane selects the trusted
certificate by its serialNumber, so two active certificates must not share
one. The issue scripts refuse a certificate whose serial is used by another
active certificate issued through them (`$PKIOTA_STATE_DIR/serials`, updated
on issue and revoke; `PKIOTA_ALLOW_SAME_SERIAL=1` skips the check). The
controller enforces the rule anyway: of two active certificates with the same
serial it installs the one issued first and reports the other as skipped.

**Log.** Every action appends one JSON line to `$PKIOTA_ACTIONS_LOG` (default
`admin/logs/actions.jsonl`). Values are raw and the scripts never rewrite or
post-process the file. Fields:
- `t_submit`: `date +%s.%N`, taken just before the transaction is sent.
- `t_confirmed`: taken just after the receipt (EVM, `--confirmations`, default
  1) or the effects (Move; the CLI waits for local execution) are returned.
- `ok`.
- `tx`: transaction hash or digest.
- `block` (EVM) or `checkpoint` (Move, queried after `t_confirmed` through
  `$MOVE_RPC_URL`).
- `id` (sha256), `thumbprint` (SHA-1), `der_len`, `not_after`.
- `label`: from `$PKIOTA_LABEL`.
- On failure, `error` holds the truncated CLI message.

Example from the smoke run:

```json
{"backend":"evm","action":"issue","label":"smoke","t_submit":1793127434.502291896,"t_confirmed":1793127436.359534503,"id":"0xfe0a4ee303e5c1b491587fd4cd1f34790adc26d0f8ca644caabc3473545dd97e","thumbprint":"0xdfee46a0e0c9bc1b75838c54a323498242a1a2a6","der_len":797,"not_after":4102444800,"ok":true,"tx":"0xb823db1e68d19eacabe32c606b68851f6219d645b30fdf5d2f13c71daf4fa1b1","block":7,"gas_used":712936}
{"backend":"move","action":"revoke","label":"smoke","t_submit":1793127611.915594919,"t_confirmed":1793127612.292680484,"id":"0xfe0a4ee303e5c1b491587fd4cd1f34790adc26d0f8ca644caabc3473545dd97e","thumbprint":"0xdfee46a0e0c9bc1b75838c54a323498242a1a2a6","ok":true,"tx":"4Jq9v6krBFeCQGEZJN987CcKSLcbaQpFu3VDR8Ky3Y6b","checkpoint":"435"}
```

The thumbprint matches `openssl x509 -inform DER -fingerprint -sha1`
(`DF:EE:46:…:A2:A6`).

**Local smoke test, 2026-10-27, on the test server:** `smoke_local_chains.sh`
passed all 15 checks:
- **EVM:** deploy, issue ×2, revoke; re-issuing a revoked certificate fails;
  a non-owner issue fails; `activeIds` holds only the remaining certificate.
- **Move:** publish, issue ×2, revoke; re-issuing a revoked certificate fails;
  a non-admin revoke fails; the events are 2 issued and 1 revoked.

Outputs are in `tests/TESTBEDS/ledger_smoke_20261027/` on the server.

## Following the ledger (for the controller)

### EVM: `eth_getLogs` (polling) on the registry address

```json
{"jsonrpc":"2.0","id":1,"method":"eth_getLogs","params":[{"address":"<EVM_REGISTRY>","fromBlock":"<EVM_DEPLOY_BLOCK or last+1>","toBlock":"latest",
  "topics":[["0x632d34415b145c6b2f5e3873323be595dd5a2d1aeede4cc575cdfbf3eed71842","0x49f59bec846fd3588d7d4900a9d7698f294a73043ed6c407d5c2cfa90b8b90d7"]]}]}
```

- `topic0` = `keccak256("CertIssued(bytes32,bytes,uint64)")` or
  `keccak256("CertRevoked(bytes32)")`, and `topic1` = id.
- `CertIssued.data` is the ABI encoding of `(bytes der, uint64 notAfter)`:
  offset `0x40`, then `notAfter`, then length and DER.
- `CertRevoked.data` is `0x`.
- Recorded on anvil (data trimmed):

```json
{"address":"0x5fbdb2315678afecb367f032d93f642f64180aa3",
 "topics":["0x632d34415b145c6b2f5e3873323be595dd5a2d1aeede4cc575cdfbf3eed71842","0xfe0a4ee303e5c1b491587fd4cd1f34790adc26d0f8ca644caabc3473545dd97e"],
 "data":"0x0000…0040 0000…f4865700 0000…031d 308203…",
 "blockHash":"0x6a77dcc0…","blockNumber":"0x7","blockTimestamp":"0x6ae0f40b",
 "transactionHash":"0xb823db1e…","transactionIndex":"0x0","logIndex":"0x0","removed":false}
{"address":"0x5fbdb2315678afecb367f032d93f642f64180aa3",
 "topics":["0x49f59bec846fd3588d7d4900a9d7698f294a73043ed6c407d5c2cfa90b8b90d7","0xfe0a4ee303e5c1b491587fd4cd1f34790adc26d0f8ca644caabc3473545dd97e"],
 "data":"0x","blockNumber":"0xb","blockTimestamp":"0x6ae0f40f","transactionHash":"0xd713b936…","logIndex":"0x0","removed":false}
```

For a backfill, use `activeIds()` and `certificate(id)` (`eth_call`), or the
logs from `EVM_DEPLOY_BLOCK`.

Checks:
- Accept only logs whose `address` is the configured registry; only its owner
  can emit them.
- Skip `removed: true` (reorg) logs.

### Move: `iotax_queryEvents` (polling with a cursor)

```json
{"jsonrpc":"2.0","id":1,"method":"iotax_queryEvents",
 "params":[{"MoveModule":{"package":"<MOVE_PACKAGE_ID>","module":"registry"}}, <cursor or null>, 50, false]}
```

- `{"MoveEventType":"<pkg>::registry::CertIssued"}` also works.
- **Result:** `{"data":[...],"nextCursor":{"txDigest":"…","eventSeq":"0"},"hasNextPage":bool}`.
  `nextCursor` stays set on the last page, so keep it and poll again with it.
- **Encoding:** `vector<u8>` fields are JSON arrays of numbers, `u64` values
  are decimal strings, and `bcs` is base64.
- Recorded on localnet (DER trimmed):

```json
{"id":{"txDigest":"2S85bQUyqGD7zMMEYGXLcw3CYWfWjJsSs7yznEqs2c8h","eventSeq":"0"},
 "packageId":"0x2739a6c7f096e2caa213173f7854374175d34a78e8f0778a2aaac3bb98fed865","transactionModule":"registry",
 "sender":"0x7f2ba6036b5f7c60655099eda8280b974b390acb34ecbb55e7474f5ea8c1f872",
 "type":"0x2739a6c7…d865::registry::CertIssued",
 "parsedJson":{"der":[48,130,3,25,48,130,2,1,"… 797 bytes"],
               "key":[254,10,78,227,3,229,193,180,145,88,127,212,205,31,52,121,10,220,38,208,248,202,100,76,170,188,52,115,84,93,217,126],
               "not_after_ms":"4102444800000",
               "registry":"0x34b8f39cc20afa65e4fb0870d4c51db67374613d1832b67e01b769e2bb4dc5f2"},
 "bcsEncoding":"base64","bcs":"NLjznMIK+mXk…","timestampMs":"1793127611420"}
{"id":{"txDigest":"4Jq9v6krBFeCQGEZJN987CcKSLcbaQpFu3VDR8Ky3Y6b","eventSeq":"0"},
 "packageId":"0x2739a6c7…d865","transactionModule":"registry","sender":"0x7f2ba603…f872",
 "type":"0x2739a6c7…d865::registry::CertRevoked",
 "parsedJson":{"key":[254,10,78,227, "… 32 bytes"],"registry":"0x34b8f39c…c5f2"},
 "bcsEncoding":"base64","bcs":"NLjznMIK…","timestampMs":"1793127612281"}
```

Checks:
- `packageId` equals the configured package.
- `parsedJson.registry` equals the configured registry.
- `sender` equals the administrator address (defence in depth: only the
  `AdminCap` holder can emit them).
- `key == sha2_256(der)`.

## Free public testnets (documentation only; not used by the automated tests)

| | IOTA EVM testnet (L2) | IOTA Rebased testnet (L1) |
| --- | --- | --- |
| RPC | `https://json-rpc.evm.testnet.iota.cafe` (chain id `0x434` = 1076, checked 2026-10-27) | `https://api.testnet.iota.cafe` (chain identifier `2304aa97`) |
| Faucet | Toolkit & Faucet `https://testnet.evm-bridge.iota.org` | `iota client faucet` (`https://faucet.testnet.iota.cafe`) |
| Explorer | `https://explorer.evm.testnet.iota.cafe` | `https://explorer.iota.org/?network=testnet` |
| Deploy | `EVM_RPC_URL=<rpc> EVM_ADMIN_KEY=<funded test key> ./evm_deploy.sh` | `iota client switch --env testnet` + faucet, then `./move_publish.sh` |

- Testnet tokens have no value. Both networks may be reset with about a
  week's notice, so the deployment must be redone after a reset.
- Use a dedicated key that only ever holds faucet funds, and never reuse a
  mainnet key.

## Legacy code (kept for the history of the paper, not maintained)

- **`mqtt/`.** It targets Stardust on the Shimmer testnet (iota-sdk 1.x Wallet
  API, tagged-data MQTT topics). That stack was replaced by IOTA Rebased, so
  the scripts no longer run.
  - The only "admin check" (`test_only_sender/2_listener_mqtt_nosign.py`)
    compares an output address, not the signer, so it can be bypassed. The
    other listeners have it commented out.
  - `env.example` contains the iota-sdk example mnemonic.
  - Private keys (`jwtRS256.key`, `out.key`) were committed in the past and
    are still in the git history: consider them compromised.
- **`smart_contracts/contracts/OCSP_v1.*.sol`.** The two files are identical.
  - There is no access control: the `restricted` modifier is never applied.
  - `createStruct` is public.
  - Revocation loops over every certificate, so gas runs out after a few
    certificates.
  - It stores PEM/TXT strings.
  - Replaced by `evm/PkIotaRegistry.sol`.
- **`smart_contracts/sc_frontend/`.** It targets the old contract ABI and a
  Wasp chain on Shimmer, with web3.js 1.x (end of life). Minimal security fixes
  were applied:
  - chain data is rendered with `textContent` instead of `innerHTML` (XSS);
  - the private key and password are no longer logged;
  - the hard-coded private key in `WalletForm.js` was removed.

  `abi.txt` at its top level belongs to another contract.
- **Old measurement data.** `tests/IOTA` holds the propagation results of the
  legacy pipeline. Some of them were post-processed by scripts that altered
  or generated values (`sum_time_*.py`, `generate_val.py`, `fix_numeri.py`,
  now removed; they remain in the git history). Do not use them as
  measurements. New measurements use `admin/` logs, which are never
  rewritten.

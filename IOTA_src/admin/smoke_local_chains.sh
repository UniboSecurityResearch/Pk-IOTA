#!/usr/bin/env bash
# Smoke test of both Pk-IOTA registries on throwaway local chains (free):
#   EVM  : anvil (ghcr.io/foundry-rs/foundry), PkIotaRegistry
#   Move : iota-localnet (iotaledger/iota-tools), pkiota::registry
# Deploys, issues two certificates, revokes one, checks that re-issuing a
# revoked certificate and acting without admin rights fail, and stores the
# raw event JSON returned by the chains (eth_getLogs / iotax_queryEvents).
#
# Usage: smoke_local_chains.sh [OUT_DIR]      (run on a Docker host)
set -euo pipefail

ADMIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$(cd "$ADMIN_DIR/.." && pwd)"
OUT="${1:-$ADMIN_DIR/logs/smoke_$(date +%Y%m%d_%H%M%S)}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
FOUNDRY_IMAGE="${FOUNDRY_IMAGE:-ghcr.io/foundry-rs/foundry:stable}"
IOTA_IMAGE="${IOTA_IMAGE:-iotaledger/iota-tools:v1.34.1-rc}"
NET=pkiota-ledger-net
LIMITS=(--cpus 2 --memory 4g)
# anvil account 0: public test key, never use it on a real network
ANVIL_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
ANVIL_KEY1=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d
FAR=4102444800 # 2100-01-01
fail=0

cleanup() {
  docker rm -f pkiota-ledger-anvil pkiota-ledger-iota >/dev/null 2>&1 || true
  docker network rm "$NET" >/dev/null 2>&1 || true
}
trap cleanup EXIT
check() { # check DESCRIPTION COMMAND...
  if "${@:2}"; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi
}
expect_fail() { if "$@"; then return 1; else return 0; fi; }

mkdir -p "$OUT/certs" "$SRC_DIR/../.cache/foundry-home" "$SRC_DIR/../.cache/move-home"
for k in 2048 3072 4096; do
  [[ -f "$OUT/certs/c$k.der" ]] || openssl req -x509 -newkey "rsa:$k" -nodes -keyout /dev/null \
    -subj "/CN=pkiota-smoke-$k" -days 30 -outform DER -out "$OUT/certs/c$k.der" 2>/dev/null
done
docker image inspect --format '{{index .RepoDigests 0}}' "$FOUNDRY_IMAGE" "$IOTA_IMAGE" > "$OUT/images.txt"

cleanup
docker network create "$NET" >/dev/null

# ---------------------------------------------------------------- EVM ------
docker run -d --name pkiota-ledger-anvil --network "$NET" "${LIMITS[@]}" \
  --entrypoint anvil "$FOUNDRY_IMAGE" --host 0.0.0.0 --block-time 1 >/dev/null
sleep 3
evm() {
  docker run --rm --network "$NET" "${LIMITS[@]}" --user 0 -e HOME=/cache \
    -e EVM_RPC_URL=http://pkiota-ledger-anvil:8545 -e EVM_ADMIN_KEY="${KEY:-$ANVIL_KEY}" \
    -e PKIOTA_STATE_DIR=/out/state_evm -e PKIOTA_ACTIONS_LOG=/out/evm_actions.jsonl -e PKIOTA_LABEL=smoke \
    -v "$SRC_DIR/../.cache/foundry-home:/cache" -v "$SRC_DIR:/work/IOTA_src" -v "$OUT:/out" \
    -w /work/IOTA_src/admin --entrypoint bash "$FOUNDRY_IMAGE" -c "$1"
}
check "evm deploy"            evm "./evm_deploy.sh"
check "evm issue 2048"        evm "./evm_issue.sh /out/certs/c2048.der $FAR"
check "evm issue 4096"        evm "./evm_issue.sh /out/certs/c4096.der $FAR"
check "evm revoke 2048"       evm "./evm_revoke.sh /out/certs/c2048.der"
evm_as_other() { KEY="$ANVIL_KEY1" evm "$1"; }
check "evm re-issue rejected"  expect_fail evm "./evm_issue.sh /out/certs/c2048.der $FAR"
check "evm non-owner rejected" expect_fail evm_as_other "./evm_issue.sh /out/certs/c3072.der $FAR"
evm 'source /out/state_evm/evm.env
  for ev in "CertIssued(bytes32 indexed,bytes,uint64)" "CertRevoked(bytes32 indexed)"; do
    cast logs --rpc-url "$EVM_RPC_URL" --from-block 0 --address "$EVM_REGISTRY" "$ev" --json
  done > /out/evm_logs.json
  cast call "$EVM_REGISTRY" "activeIds()(bytes32[])" --rpc-url "$EVM_RPC_URL" > /out/evm_active_ids.txt'
id4096="0x$(sha256sum "$OUT/certs/c4096.der" | cut -d' ' -f1)"
check "evm activeIds == {4096}" grep -qi "^\[$id4096\]$" "$OUT/evm_active_ids.txt"

# --------------------------------------------------------------- Move ------
docker run -d --name pkiota-ledger-iota --network "$NET" "${LIMITS[@]}" -e RUST_LOG=warn \
  -v "$SRC_DIR:/work/IOTA_src" -v "$OUT:/out" -v "$SRC_DIR/../.cache/move-home:/root/.move" \
  --entrypoint iota-localnet "$IOTA_IMAGE" start --force-regenesis --with-faucet --with-grpc >/dev/null
move_run() {
  docker exec -e MOVE_CLIENT_CONFIG=/cfg/client.yaml -e MOVE_RPC_URL=http://127.0.0.1:9000 \
    -e PKIOTA_STATE_DIR=/out/state_move -e PKIOTA_ACTIONS_LOG=/out/move_actions.jsonl -e PKIOTA_LABEL=smoke \
    -w /work/IOTA_src/admin pkiota-ledger-iota bash -c "$1"
}
move_run 'for i in $(seq 1 90); do curl -s -o /dev/null http://127.0.0.1:9123/ && break; sleep 2; done
  mkdir -p /cfg && iota client --client.config /cfg/client.yaml -y envs >/dev/null 2>&1
  iota client --client.config /cfg/client.yaml new-env --alias local --rpc http://127.0.0.1:9000 \
    --grpc http://127.0.0.1:50051 --faucet http://127.0.0.1:9123/v1/gas >/dev/null
  iota client --client.config /cfg/client.yaml switch --env local >/dev/null
  iota client --client.config /cfg/client.yaml faucet >/dev/null
  for i in $(seq 1 30); do iota client --client.config /cfg/client.yaml gas --json | grep -q gasCoinId && break; sleep 2; done'
check "move publish"            move_run "./move_publish.sh"
check "move issue 2048"         move_run "./move_issue.sh /out/certs/c2048.der $FAR"
check "move issue 4096"         move_run "./move_issue.sh /out/certs/c4096.der $FAR"
check "move revoke 2048"        move_run "./move_revoke.sh /out/certs/c2048.der"
check "move re-issue rejected"  expect_fail move_run "./move_issue.sh /out/certs/c2048.der $FAR"
# A second address without the AdminCap tries to revoke (last client action).
move_run 'C=/cfg/client.yaml
  iota client --client.config $C new-address --key-scheme ed25519 --alias other >/dev/null
  iota client --client.config $C switch --address other >/dev/null
  iota client --client.config $C faucet >/dev/null; sleep 5'
check "move non-admin rejected" expect_fail move_run "./move_revoke.sh /out/certs/c4096.der"
move_run 'source /out/state_move/move.env
  curl -s -X POST -H "Content-Type: application/json" -d "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"iotax_queryEvents\",\"params\":[{\"MoveModule\":{\"package\":\"$MOVE_PACKAGE_ID\",\"module\":\"registry\"}},null,50,false]}" \
    http://127.0.0.1:9000 > /out/move_events.json'
check "move events: 2 issued + 1 revoked" bash -c "[[ \$(grep -o '::registry::CertIssued\"' '$OUT/move_events.json' | wc -l) -eq 2 && \$(grep -o '::registry::CertRevoked\"' '$OUT/move_events.json' | wc -l) -eq 1 ]]"

echo "outputs in $OUT"
exit "$fail"

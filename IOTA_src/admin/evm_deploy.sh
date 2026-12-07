#!/usr/bin/env bash
# Deploy PkIotaRegistry; the deployer key becomes the registry owner.
# Writes EVM_REGISTRY and EVM_DEPLOY_BLOCK to $PKIOTA_STATE_DIR/evm.env.
# Run where forge and cast are available (ghcr.io/foundry-rs/foundry image).
# Usage: evm_deploy.sh
source "$(dirname "$0")/common.sh"
require_vars EVM_RPC_URL EVM_ADMIN_KEY

t_submit="$(now)"
rc=0
out="$(forge create --root "$ADMIN_DIR/../evm" src/PkIotaRegistry.sol:PkIotaRegistry \
  --rpc-url "$EVM_RPC_URL" --private-key "$EVM_ADMIN_KEY" $(evm_fee_flag) --broadcast --json 2>&1)" || rc=$?
t_confirmed="$(now)"

addr="$(printf '%s' "$out" | json_field deployedTo || true)"
tx="$(printf '%s' "$out" | json_field transactionHash || true)"
if [[ $rc -ne 0 || -z "$addr" ]]; then
  log_action "{\"backend\":\"evm\",\"action\":\"deploy\",\"label\":\"${PKIOTA_LABEL:-}\",\"t_submit\":$t_submit,\"t_confirmed\":$t_confirmed,\"ok\":false,\"error\":\"$(printf '%s' "$out" | json_escape)\"}"
  exit 1
fi
block="$(cast receipt "$tx" blockNumber --rpc-url "$EVM_RPC_URL")"
set_state evm.env EVM_REGISTRY "$addr"
set_state evm.env EVM_DEPLOY_BLOCK "$block"
log_action "{\"backend\":\"evm\",\"action\":\"deploy\",\"label\":\"${PKIOTA_LABEL:-}\",\"t_submit\":$t_submit,\"t_confirmed\":$t_confirmed,\"ok\":true,\"tx\":\"$tx\",\"block\":$block,\"registry\":\"$addr\"}"

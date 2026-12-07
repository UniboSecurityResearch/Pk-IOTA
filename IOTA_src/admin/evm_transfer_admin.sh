#!/usr/bin/env bash
# Hand the administrator role of the EVM registry to another account, in the
# two steps of PkIotaRegistry: transferOwnership (current owner), then
# acceptOwnership (new owner). The controller follows OwnershipTransferred.
# Usage: evm_transfer_admin.sh <new-admin-private-key>
source "$(dirname "$0")/common.sh"
[[ $# -eq 1 ]] || die "usage: $(basename "$0") <new-admin-private-key>"
require_vars EVM_RPC_URL EVM_ADMIN_KEY EVM_REGISTRY
newkey="$1"
new="$(cast wallet address --private-key "$newkey")"

t_submit="$(now)"
rc=0
out1="$(cast send "$EVM_REGISTRY" "transferOwnership(address)" "$new" \
  --rpc-url "$EVM_RPC_URL" --private-key "$EVM_ADMIN_KEY" $(evm_fee_flag) \
  --confirmations "${EVM_CONFIRMATIONS:-1}" --json 2>&1)" || rc=$?
out2=""
if [[ $rc -eq 0 && "$(printf '%s' "$out1" | json_field status || true)" == "0x1" ]]; then
  out2="$(cast send "$EVM_REGISTRY" "acceptOwnership()" \
    --rpc-url "$EVM_RPC_URL" --private-key "$newkey" $(evm_fee_flag) \
    --confirmations "${EVM_CONFIRMATIONS:-1}" --json 2>&1)" || rc=$?
fi
t_confirmed="$(now)"

common="\"backend\":\"evm\",\"action\":\"transfer_admin\",\"label\":\"${PKIOTA_LABEL:-}\",\"t_submit\":$t_submit,\"t_confirmed\":$t_confirmed,\"new_admin\":\"$new\""
status2="$(printf '%s' "$out2" | json_field status || true)"
if [[ $rc -ne 0 || "$status2" != "0x1" ]]; then
  log_action "{$common,\"ok\":false,\"error\":\"$(printf '%s %s' "$out1" "$out2" | tail -c 400 | json_escape)\"}"
  exit 1
fi
tx1="$(printf '%s' "$out1" | json_field transactionHash)"
tx2="$(printf '%s' "$out2" | json_field transactionHash)"
log_action "{$common,\"ok\":true,\"tx\":\"$tx2\",\"tx_transfer\":\"$tx1\"}"

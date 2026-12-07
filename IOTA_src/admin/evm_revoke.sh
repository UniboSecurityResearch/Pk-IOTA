#!/usr/bin/env bash
# Revoke a certificate on the EVM registry.
# Usage: evm_revoke.sh <cert.der|cert.pem|0x<sha256 id>>
source "$(dirname "$0")/common.sh"
[[ $# -eq 1 ]] || die "usage: $(basename "$0") <cert.der|cert.pem|0x<sha256-of-der>>"
require_vars EVM_RPC_URL EVM_ADMIN_KEY EVM_REGISTRY

thumb=""
if [[ "$1" =~ ^0x[0-9a-fA-F]{64}$ ]]; then
  id="$1"
else
  id="0x$(der_sha256 "$1")"
  thumb="0x$(der_sha1 "$1")"
fi

t_submit="$(now)"
rc=0
out="$(cast send "$EVM_REGISTRY" "revoke(bytes32)" "$id" \
  --rpc-url "$EVM_RPC_URL" --private-key "$EVM_ADMIN_KEY" $(evm_fee_flag) \
  --confirmations "${EVM_CONFIRMATIONS:-1}" --json 2>&1)" || rc=$?
t_confirmed="$(now)"

common="\"backend\":\"evm\",\"action\":\"revoke\",\"label\":\"${PKIOTA_LABEL:-}\",\"t_submit\":$t_submit,\"t_confirmed\":$t_confirmed,\"id\":\"$id\",\"thumbprint\":\"$thumb\""
status="$(printf '%s' "$out" | json_field status || true)"
if [[ $rc -ne 0 || "$status" != "0x1" ]]; then
  log_action "{$common,\"ok\":false,\"error\":\"$(printf '%s' "$out" | json_escape)\"}"
  exit 1
fi
tx="$(printf '%s' "$out" | json_field transactionHash)"
block="$(printf '%d' "$(printf '%s' "$out" | json_field blockNumber)")"
gas="$(printf '%d' "$(printf '%s' "$out" | json_field gasUsed)")"
log_action "{$common,\"ok\":true,\"tx\":\"$tx\",\"block\":$block,\"gas_used\":$gas}"
serial_revoked "$id"

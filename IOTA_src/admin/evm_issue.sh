#!/usr/bin/env bash
# Publish a trusted certificate on the EVM registry.
# Usage: evm_issue.sh <cert.der|cert.pem> <notAfter: unix seconds>
source "$(dirname "$0")/common.sh"
[[ $# -eq 2 ]] || die "usage: $(basename "$0") <cert.der|cert.pem> <notAfter-unix-seconds>"
require_vars EVM_RPC_URL EVM_ADMIN_KEY EVM_REGISTRY
cert="$1"
not_after="$2"
[[ "$not_after" =~ ^[0-9]+$ ]] || die "notAfter must be unix seconds"

hex="$(der_hex "$cert")"
id="0x$(der_sha256 "$cert")"
thumb="0x$(der_sha1 "$cert")"
len="$(der_len "$cert")"
serial_check "$cert" "$id"

t_submit="$(now)"
rc=0
out="$(cast send "$EVM_REGISTRY" "issue(bytes,uint64)" "0x$hex" "$not_after" \
  --rpc-url "$EVM_RPC_URL" --private-key "$EVM_ADMIN_KEY" $(evm_fee_flag) \
  --confirmations "${EVM_CONFIRMATIONS:-1}" --json 2>&1)" || rc=$?
t_confirmed="$(now)"

common="\"backend\":\"evm\",\"action\":\"issue\",\"label\":\"${PKIOTA_LABEL:-}\",\"t_submit\":$t_submit,\"t_confirmed\":$t_confirmed,\"id\":\"$id\",\"thumbprint\":\"$thumb\",\"der_len\":$len,\"not_after\":$not_after"
status="$(printf '%s' "$out" | json_field status || true)"
if [[ $rc -ne 0 || "$status" != "0x1" ]]; then
  log_action "{$common,\"ok\":false,\"error\":\"$(printf '%s' "$out" | json_escape)\"}"
  exit 1
fi
tx="$(printf '%s' "$out" | json_field transactionHash)"
block="$(printf '%d' "$(printf '%s' "$out" | json_field blockNumber)")"
gas="$(printf '%d' "$(printf '%s' "$out" | json_field gasUsed)")"
log_action "{$common,\"ok\":true,\"tx\":\"$tx\",\"block\":$block,\"gas_used\":$gas}"
serial_issued "$cert" "$id"

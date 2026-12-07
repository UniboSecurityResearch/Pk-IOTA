#!/usr/bin/env bash
# Publish a trusted certificate on the Move registry.
# Usage: move_issue.sh <cert.der|cert.pem> <notAfter: unix seconds>
source "$(dirname "$0")/common.sh"
[[ $# -eq 2 ]] || die "usage: $(basename "$0") <cert.der|cert.pem> <notAfter-unix-seconds>"
require_vars MOVE_PACKAGE_ID MOVE_REGISTRY_ID MOVE_ADMINCAP_ID
cert="$1"
not_after="$2"
[[ "$not_after" =~ ^[0-9]+$ ]] || die "notAfter must be unix seconds"

arr="$(der_u8_array "$cert")"
id="0x$(der_sha256 "$cert")"
thumb="0x$(der_sha1 "$cert")"
len="$(der_len "$cert")"
serial_check "$cert" "$id"

t_submit="$(now)"
rc=0
out="$(iota_cli call --package "$MOVE_PACKAGE_ID" --module registry --function issue \
  --args "$MOVE_ADMINCAP_ID" "$MOVE_REGISTRY_ID" "$arr" "$((not_after * 1000))" 0x6 \
  --gas-budget "${MOVE_GAS_BUDGET:-100000000}" 2>&1)" || rc=$?
t_confirmed="$(now)"

digest="$(printf '%s' "$out" | json_field digest || true)"
status="$(printf '%s' "$out" | move_effects_status || true)"
common="\"backend\":\"move\",\"action\":\"issue\",\"label\":\"${PKIOTA_LABEL:-}\",\"t_submit\":$t_submit,\"t_confirmed\":$t_confirmed,\"id\":\"$id\",\"thumbprint\":\"$thumb\",\"der_len\":$len,\"not_after\":$not_after"
if [[ $rc -ne 0 || "$status" != success ]]; then
  log_action "{$common,\"ok\":false,\"tx\":\"$digest\",\"error\":\"$(printf '%s' "$out" | tail -c 400 | json_escape)\"}"
  exit 1
fi
cp="$(move_checkpoint "$digest")"
log_action "{$common,\"ok\":true,\"tx\":\"$digest\",\"checkpoint\":\"$cp\"}"
serial_issued "$cert" "$id"

#!/usr/bin/env bash
# Revoke a certificate on the Move registry.
# Usage: move_revoke.sh <cert.der|cert.pem|0x<sha256 id>>
source "$(dirname "$0")/common.sh"
[[ $# -eq 1 ]] || die "usage: $(basename "$0") <cert.der|cert.pem|0x<sha256-of-der>>"
require_vars MOVE_PACKAGE_ID MOVE_REGISTRY_ID MOVE_ADMINCAP_ID

thumb=""
if [[ "$1" =~ ^0x[0-9a-fA-F]{64}$ ]]; then
  id="$1"
else
  id="0x$(der_sha256 "$1")"
  thumb="0x$(der_sha1 "$1")"
fi
key="$(hex_u8_array "$id")"

t_submit="$(now)"
rc=0
out="$(iota_cli call --package "$MOVE_PACKAGE_ID" --module registry --function revoke \
  --args "$MOVE_ADMINCAP_ID" "$MOVE_REGISTRY_ID" "$key" \
  --gas-budget "${MOVE_GAS_BUDGET:-100000000}" 2>&1)" || rc=$?
t_confirmed="$(now)"

digest="$(printf '%s' "$out" | json_field digest || true)"
status="$(printf '%s' "$out" | move_effects_status || true)"
common="\"backend\":\"move\",\"action\":\"revoke\",\"label\":\"${PKIOTA_LABEL:-}\",\"t_submit\":$t_submit,\"t_confirmed\":$t_confirmed,\"id\":\"$id\",\"thumbprint\":\"$thumb\""
if [[ $rc -ne 0 || "$status" != success ]]; then
  log_action "{$common,\"ok\":false,\"tx\":\"$digest\",\"error\":\"$(printf '%s' "$out" | tail -c 400 | json_escape)\"}"
  exit 1
fi
cp="$(move_checkpoint "$digest")"
log_action "{$common,\"ok\":true,\"tx\":\"$digest\",\"checkpoint\":\"$cp\"}"
serial_revoked "$id"

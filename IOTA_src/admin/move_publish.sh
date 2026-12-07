#!/usr/bin/env bash
# Publish the pkiota Move package with the active address of the iota client
# configuration ($MOVE_CLIENT_CONFIG), which receives the AdminCap.
# Writes MOVE_PACKAGE_ID, MOVE_REGISTRY_ID, MOVE_ADMINCAP_ID to
# $PKIOTA_STATE_DIR/move.env. Run where the `iota` CLI is available
# (iotaledger/iota-tools image).
# Usage: move_publish.sh
source "$(dirname "$0")/common.sh"

# Build in a scratch copy: publishing writes build/ and Move.lock.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp -r "$ADMIN_DIR/../move/pkiota" "$work/pkiota"
rm -rf "$work/pkiota/build" "$work/pkiota/Move.lock"

t_submit="$(now)"
rc=0
out="$(iota_cli publish --gas-budget "${MOVE_GAS_BUDGET:-200000000}" "$work/pkiota" 2>"$work/err")" || rc=$?
t_confirmed="$(now)"

digest="$(printf '%s' "$out" | json_field digest || true)"
status="$(printf '%s' "$out" | move_effects_status || true)"
common="\"backend\":\"move\",\"action\":\"publish\",\"label\":\"${PKIOTA_LABEL:-}\",\"t_submit\":$t_submit,\"t_confirmed\":$t_confirmed"
if [[ $rc -ne 0 || "$status" != success ]]; then
  log_action "{$common,\"ok\":false,\"tx\":\"$digest\",\"error\":\"$( (cat "$work/err"; printf '%s' "$out") | tail -c 400 | json_escape)\"}"
  exit 1
fi
pkg="$(printf '%s' "$out" | json_field packageId)"
reg="$(printf '%s\n' "$out" | awk '/::registry::Registry"/ {getline; print; exit}' | grep -o '0x[0-9a-f]*')"
cap="$(printf '%s\n' "$out" | awk '/::registry::AdminCap"/ {getline; print; exit}' | grep -o '0x[0-9a-f]*')"
[[ -n "$pkg" && -n "$reg" && -n "$cap" ]] || die "could not parse package/registry/AdminCap ids"
set_state move.env MOVE_PACKAGE_ID "$pkg"
set_state move.env MOVE_REGISTRY_ID "$reg"
set_state move.env MOVE_ADMINCAP_ID "$cap"
cp="$(move_checkpoint "$digest")"
log_action "{$common,\"ok\":true,\"tx\":\"$digest\",\"checkpoint\":\"$cp\",\"package\":\"$pkg\",\"registry\":\"$reg\",\"admin_cap\":\"$cap\"}"

#!/usr/bin/env bash
# Hand the administrator role of the Move registry to another address: the
# AdminCap is transferred to it. The controller (admin_cap configured)
# follows the first certificate event of a transaction that uses it.
# Usage: move_transfer_admin.sh <new-admin-address>
source "$(dirname "$0")/common.sh"
[[ $# -eq 1 ]] || die "usage: $(basename "$0") <new-admin-address>"
require_vars MOVE_ADMINCAP_ID
new="$1"

t_submit="$(now)"
rc=0
out="$(iota_cli transfer --to "$new" --object-id "$MOVE_ADMINCAP_ID" \
  --gas-budget "${MOVE_GAS_BUDGET:-100000000}" 2>&1)" || rc=$?
t_confirmed="$(now)"

digest="$(printf '%s' "$out" | json_field digest || true)"
status="$(printf '%s' "$out" | move_effects_status || true)"
common="\"backend\":\"move\",\"action\":\"transfer_admin\",\"label\":\"${PKIOTA_LABEL:-}\",\"t_submit\":$t_submit,\"t_confirmed\":$t_confirmed,\"new_admin\":\"$new\""
if [[ $rc -ne 0 || "$status" != success ]]; then
  log_action "{$common,\"ok\":false,\"tx\":\"$digest\",\"error\":\"$(printf '%s' "$out" | tail -c 400 | json_escape)\"}"
  exit 1
fi
log_action "{$common,\"ok\":true,\"tx\":\"$digest\"}"

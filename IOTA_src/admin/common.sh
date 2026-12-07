# Shared helpers of the Pk-IOTA administrator scripts (sourced, not run).
#
# Configuration comes from the environment, then from $PKIOTA_ADMIN_ENV
# (default: .env next to these scripts, never committed), then from the state
# files written by evm_deploy.sh / move_publish.sh in $PKIOTA_STATE_DIR.
#
# Every action appends ONE JSON line to $PKIOTA_ACTIONS_LOG with raw values:
#   t_submit     date +%s.%N right before the transaction is sent
#   t_confirmed  date +%s.%N right after the receipt / effects are returned
# The log is never rewritten or post-processed by these scripts.

set -euo pipefail

ADMIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKIOTA_ADMIN_ENV="${PKIOTA_ADMIN_ENV:-$ADMIN_DIR/.env}"
PKIOTA_STATE_DIR="${PKIOTA_STATE_DIR:-$ADMIN_DIR/state}"
PKIOTA_ACTIONS_LOG="${PKIOTA_ACTIONS_LOG:-$ADMIN_DIR/logs/actions.jsonl}"

# shellcheck disable=SC1090
[[ -f "$PKIOTA_ADMIN_ENV" ]] && source "$PKIOTA_ADMIN_ENV"
for f in "$PKIOTA_STATE_DIR"/evm.env "$PKIOTA_STATE_DIR"/move.env; do
  # shellcheck disable=SC1090
  [[ -f "$f" ]] && source "$f"
done
mkdir -p "$(dirname "$PKIOTA_ACTIONS_LOG")" "$PKIOTA_STATE_DIR"

now() { date +%s.%N; }
die() { echo "$(basename "$0"): $*" >&2; exit 1; }

require_vars() {
  local v
  for v in "$@"; do
    [[ -n "${!v:-}" ]] || die "$v is not set (see .env.example)"
  done
}

# DER bytes of a certificate stored as DER or PEM.
der_bytes() {
  local f="$1"
  [[ -s "$f" ]] || die "certificate file not found or empty: $f"
  if grep -aq -- '-----BEGIN CERTIFICATE-----' "$f"; then
    sed -n '/-----BEGIN CERTIFICATE-----/,/-----END CERTIFICATE-----/p' "$f" \
      | sed '1d;$d' | base64 -d
  else
    cat "$f"
  fi
}

der_hex()    { der_bytes "$1" | od -An -v -tx1 | tr -d ' \n'; }
der_len()    { der_bytes "$1" | wc -c | tr -d ' '; }
der_sha256() { der_bytes "$1" | sha256sum | cut -d' ' -f1; }
# OPC UA thumbprint, i.e. what the P4 switch matches.
der_sha1()   { der_bytes "$1" | sha1sum | cut -d' ' -f1; }
# "[48,130,...]": vector<u8> argument of `iota client call`.
der_u8_array() { der_bytes "$1" | od -An -v -tu1 | tr -s ' \n' ',' | sed 's/^,//; s/,$//; s/^/[/; s/$/]/'; }
hex_u8_array() {
  local h="${1#0x}" out="" i
  for ((i = 0; i < ${#h}; i += 2)); do out+="${out:+,}$((16#${h:i:2}))"; done
  printf '[%s]\n' "$out"
}

# ---- serial numbers (sender_check_v2) ---------------------------------------
# sender_check_v2 selects the trusted certificate by its serialNumber, so two
# active certificates must not share one: the issue scripts refuse a
# certificate whose serial is used by an active certificate issued through
# these tools ($PKIOTA_STATE_DIR/serials, lines "<serial> <id>"). The
# controller enforces the rule anyway (it installs only the first one issued);
# PKIOTA_ALLOW_SAME_SERIAL=1 skips this check.

# serialNumber content octets (hex) of a certificate, read as the switch does:
# SEQUENCE { SEQUENCE { [0] {INTEGER 2}, INTEGER serial ... } }.
der_serial() {
  local h i=0 n f
  h="$(der_hex "$1")"
  for f in outer tbs; do
    [[ "${h:2*i:2}" == 30 ]] || return 1
    case "${h:2*i+2:2}" in
      82) i=$((i + 4)) ;;
      81) i=$((i + 3)) ;;
      *) return 1 ;;
    esac
  done
  [[ "${h:2*i:10}" == a003020102 && "${h:2*i+10:2}" == 02 ]] || return 1
  n=$((16#${h:2*i+12:2}))
  ((n >= 1 && n <= 21)) || return 1
  echo "${h:2*i+14:2*n}"
}

# serial_check CERT ID: fails if another active certificate has its serial.
serial_check() {
  [[ "${PKIOTA_ALLOW_SAME_SERIAL:-0}" == 1 ]] && return 0
  local serial other
  serial="$(der_serial "$1")" || die "cannot read the serialNumber of $1 (X.509 v3 DER expected)"
  other="$(awk -v s="$serial" -v id="$2" '$1 == s && $2 != id {print $2; exit}' "$PKIOTA_STATE_DIR/serials" 2>/dev/null || true)"
  [[ -z "$other" ]] || die "serialNumber $serial already used by the active certificate $other: regenerate the certificate with another serial (sender_check_v2 selects certificates by serial)"
}

serial_issued() { # serial_issued CERT ID
  local serial
  serial="$(der_serial "$1")" || return 0
  printf '%s %s\n' "$serial" "$2" >> "$PKIOTA_STATE_DIR/serials"
}

serial_revoked() { # serial_revoked ID
  local f="$PKIOTA_STATE_DIR/serials"
  [[ -f "$f" ]] || return 0
  awk -v id="$1" '$2 != id' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}

# First "key": "value" (or number) occurrence in a JSON document.
json_field() {
  tr -d '\n' | grep -o "\"$1\" *: *\(\"[^\"]*\"\|[0-9][0-9]*\|null\|true\|false\)" | head -1 \
    | sed 's/^"[^"]*" *: *//; s/^"//; s/"$//'
}

# The IOTA EVM RPC has no eth_feeHistory / eth_maxPriorityFeePerGas, so
# EIP-1559 fee estimation fails there: EVM_LEGACY=1 sends legacy (gasPrice)
# transactions. Used unquoted: expands to nothing otherwise.
evm_fee_flag() { [[ "${EVM_LEGACY:-0}" == 1 ]] && echo --legacy || true; }

# Error text safe to embed in a JSON string.
json_escape() { tr '\n\t' '  ' | cut -c1-400 | sed 's/\\/\\\\/g; s/"/\\"/g'; }

log_action() {
  printf '%s\n' "$1" >> "$PKIOTA_ACTIONS_LOG"
  printf '%s\n' "$1"
}

set_state() { # set_state FILE KEY VALUE
  local file="$PKIOTA_STATE_DIR/$1"
  touch "$file"
  grep -v "^$2=" "$file" > "$file.tmp" || true
  echo "$2=$3" >> "$file.tmp"
  mv "$file.tmp" "$file"
}

# ---- IOTA Rebased (Move) ----------------------------------------------------

iota_cli() {
  if [[ -n "${MOVE_CLIENT_CONFIG:-}" ]]; then
    iota client --client.config "$MOVE_CLIENT_CONFIG" --json "$@"
  else
    iota client --json "$@"
  fi
}

# Effects status ("success" / "failure") of an `iota client --json` output.
move_effects_status() {
  tr -d '\n' | grep -o '"status": *{ *"status": *"[a-z]*"' | head -1 | grep -o '"[a-z]*"$' | tr -d '"'
}

# Checkpoint of a transaction digest (empty if unknown or no MOVE_RPC_URL).
# Queried after t_confirmed, so it does not affect the timing.
move_checkpoint() {
  [[ -n "${MOVE_RPC_URL:-}" ]] || return 0
  local i out cp
  for i in 1 2 3 4 5 6 7 8 9 10; do
    out="$(curl -s -X POST -H 'Content-Type: application/json' \
      -d "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"iota_getTransactionBlock\",\"params\":[\"$1\",{}]}" \
      "$MOVE_RPC_URL" || true)"
    cp="$(printf '%s' "$out" | json_field checkpoint || true)"
    if [[ -n "$cp" && "$cp" != null ]]; then echo "$cp"; return 0; fi
    sleep 0.5
  done
}

# Helpers shared by the overhead runners (sourced, not run): P4 variants and
# programming / verification of the Pk-IOTA tables through simple_switch_CLI.

PKIOTA_TESTBEDS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The measured data planes. v1 = the variants of the original campaigns.
PKIOTA_ALL_VARIANTS="ip_forward opcua_forward extraction extraction_v2 sender_check sender_check_v2"
PKIOTA_V1_VARIANTS="ip_forward opcua_forward extraction"

# pkiota_expand_variants SPEC: canonical, space separated variant list.
# SPEC: all | v1 | v2 | both | a variant | a comma/space separated list.
pkiota_expand_variants() {
  local spec="$1" v out=()
  case "$spec" in
    all) echo "$PKIOTA_ALL_VARIANTS"; return 0 ;;
    v1) echo "$PKIOTA_V1_VARIANTS"; return 0 ;;
    v2) echo "extraction_v2 sender_check sender_check_v2"; return 0 ;;
    both) echo "opcua_forward extraction"; return 0 ;;
  esac
  for v in ${spec//,/ }; do
    case "$v" in
      forward|opcua_forward) out+=("opcua_forward") ;;
      ip_forward|extraction|extraction_v2|sender_check|sender_check_v2) out+=("$v") ;;
      *) echo "Invalid variant: $v (expected: $PKIOTA_ALL_VARIANTS, all, v1, v2, both)" >&2; return 1 ;;
    esac
  done
  [[ ${#out[@]} -gt 0 ]] || { echo "Empty variant list" >&2; return 1; }
  echo "${out[*]}"
}

# Variants that match certificates (need thumbprint_table entries).
pkiota_is_checking_variant() {
  case "$1" in extraction|extraction_v2|sender_check|sender_check_v2) return 0 ;; esac
  return 1
}

# Fail-closed variants of testbeds/p4src.
pkiota_is_v2_variant() {
  case "$1" in extraction_v2|sender_check|sender_check_v2) return 0 ;; esac
  return 1
}

# pkiota_sender_args VARIANT: pkiota_table_commands.py option that programs
# the sender certificate tables of VARIANT (nothing for the others).
pkiota_sender_args() {
  case "$1" in
    sender_check) echo "--sender" ;;
    sender_check_v2) echo "--sender-blocks" ;;
  esac
}

# Tables filled from the certificates (removed from commands.txt templates).
PKIOTA_CERT_TABLES_RE='thumbprint_table|sender_cert_table|trusted_serial|cert_block'

# pkiota_flatten VARIANT OUT.p4: self-contained source of a v2 variant.
pkiota_flatten() {
  "$PKIOTA_TESTBEDS_DIR/p4src/flatten.sh" "$1" "$2"
}

# pkiota_table_commands ARGS...: see pkiota_table_commands.py.
pkiota_table_commands() {
  python3 "$PKIOTA_TESTBEDS_DIR/pkiota_table_commands.py" "$@"
}

# pkiota_apply_commands LAB DEVICE HOST_FILE SHARED_PATH LOG
# Pipes a commands file (comment lines removed) into simple_switch_CLI on
# DEVICE. HOST_FILE must be visible in the device as SHARED_PATH.
pkiota_apply_commands() {
  local lab="$1" dev="$2" host_file="$3" shared_path="$4" log="$5"
  [[ -s "$host_file" ]] || { echo "empty commands file $host_file" >&2; return 1; }
  kathara exec -d "$lab" "$dev" -- sh -lc "grep -v '^#' '$shared_path' | simple_switch_CLI" >>"$log" 2>&1
}

# pkiota_verify_tables LAB DEVICE COMMANDS_FILE LOG
# The tables of DEVICE must hold exactly the entries announced by the
# "# expect <table> <n>" lines of COMMANDS_FILE (simple_switch_CLI exits 0
# even when a table_add fails, so the counts are read back).
pkiota_verify_tables() {
  local lab="$1" dev="$2" cmds="$3" log="$4" _hash _expect table want got bad=0
  while read -r _hash _expect table want; do
    got="$(kathara exec -d "$lab" "$dev" -- sh -lc "printf 'table_num_entries $table\n' | simple_switch_CLI" 2>/dev/null \
      | grep -oE 'RuntimeCmd: [0-9]+' | grep -oE '[0-9]+$' | tail -1)"
    echo "verify $dev $table expected=$want got=${got:-none}" >>"$log"
    if [[ "$got" != "$want" ]]; then
      echo "Table check FAILED on $dev: $table has ${got:-?} entries, expected $want (see $log)" >&2
      bad=1
    fi
  done < <(grep '^# expect ' "$cmds")
  return "$bad"
}

# Log level the switches of a lab start with (simple_switch --log-level; its
# default, trace, formats every per-packet message), for the run metadata.
pkiota_switch_log_level() {
  local lv
  lv="$(cat "$1"/*.startup 2>/dev/null | sed -n 's/.*--log-level \([a-z]*\).*/\1/p' | sort -u | paste -sd, -)"
  echo "${lv:-trace}"
}

# Image digest of the P4 switch image, for the run metadata.
pkiota_p4_image_id() {
  local img="${1:-kathara/p4}"
  docker image inspect --format '{{if .RepoDigests}}{{index .RepoDigests 0}}{{else}}{{.Id}}{{end}}' "$img" 2>/dev/null || echo unknown
}

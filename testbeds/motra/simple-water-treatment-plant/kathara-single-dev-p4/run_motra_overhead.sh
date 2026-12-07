#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  run_motra_overhead.sh [--lab-dir DIR] [--runs N] [--first-run N] [--variant V] [--out-dir DIR] [--duration-sec SEC] [--warmup-sec SEC] [--start-timeout SEC]

Options:
  --lab-dir DIR       Path to MOTRA Kathara lab (default: directory of this script)
  --runs N            Number of paired runs (default: 3)
  --first-run N       Index of the first run (default: 1): the runs N..RUNS are made, e.g.
                      to complete a campaign in the same output directory
  --variant V         ip_forward | opcua_forward | extraction | extraction_v2 | sender_check | sender_check_v2 |
                      forward | both | v1 | v2 | all, or a comma separated list
                      (default: all = the five variants)
  --out-dir DIR       Output root (default: <lab-dir>/overhead_runs_<timestamp>)
  --duration-sec SEC  Capture duration per variant run (default: 3600)
  --warmup-sec SEC    Wait after lstart before capture starts (default: 30)
  --start-timeout SEC Maximum time allowed for kathara lstart (default: 180)
  -h, --help          Show this help

Output layout:
  <out-dir>/run_XX/<variant>/*.pcap
  <out-dir>/run_XX/<variant>/metadata.env
  <out-dir>/run_XX/<variant>/s_*.log
EOF
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../../lib_pkiota_tables.sh
source "$SCRIPT_DIR/../../../lib_pkiota_tables.sh"
# shellcheck source=../../../lib_host_load.sh
source "$SCRIPT_DIR/../../../lib_host_load.sh"
LAB_DIR="$SCRIPT_DIR"
RUNS=3
FIRST_RUN=1
VARIANT="all"
OUT_DIR=""
DURATION_SEC=3600
WARMUP_SEC=30
START_TIMEOUT_SEC=180
PORT=4840

while [[ $# -gt 0 ]]; do
  case "$1" in
    --lab-dir) LAB_DIR="${2:-}"; shift 2 ;;
    --runs) RUNS="${2:-}"; shift 2 ;;
    --first-run) FIRST_RUN="${2:-}"; shift 2 ;;
    --variant) VARIANT="${2:-}"; shift 2 ;;
    --out-dir) OUT_DIR="${2:-}"; shift 2 ;;
    --duration-sec) DURATION_SEC="${2:-}"; shift 2 ;;
    --warmup-sec) WARMUP_SEC="${2:-}"; shift 2 ;;
    --start-timeout) START_TIMEOUT_SEC="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done

if ! [[ "$RUNS" =~ ^[0-9]+$ ]] || [[ "$RUNS" -lt 1 ]]; then
  echo "Invalid --runs value: $RUNS" >&2
  exit 1
fi
if ! [[ "$FIRST_RUN" =~ ^[0-9]+$ ]] || [[ "$FIRST_RUN" -lt 1 ]] || [[ "$FIRST_RUN" -gt "$RUNS" ]]; then
  echo "Invalid --first-run value: $FIRST_RUN (1..$RUNS)" >&2
  exit 1
fi
if ! [[ "$DURATION_SEC" =~ ^[0-9]+$ ]] || [[ "$DURATION_SEC" -lt 1 ]]; then
  echo "Invalid --duration-sec value: $DURATION_SEC" >&2
  exit 1
fi
if ! [[ "$WARMUP_SEC" =~ ^[0-9]+$ ]] || [[ "$WARMUP_SEC" -lt 0 ]]; then
  echo "Invalid --warmup-sec value: $WARMUP_SEC" >&2
  exit 1
fi
if ! [[ "$START_TIMEOUT_SEC" =~ ^[0-9]+$ ]] || [[ "$START_TIMEOUT_SEC" -lt 10 ]]; then
  echo "Invalid --start-timeout value: $START_TIMEOUT_SEC (min 10)" >&2
  exit 1
fi
variant_expansion="$(pkiota_expand_variants "$VARIANT")" || exit 1
read -r -a VARIANTS_TO_RUN <<< "$variant_expansion"

if [[ -z "$OUT_DIR" ]]; then
  OUT_DIR="$LAB_DIR/overhead_runs_$(date +%Y%m%d_%H%M%S)"
fi

for required in "$LAB_DIR/lab.conf" "$LAB_DIR/set_p4_variant.sh"; do
  if [[ ! -f "$required" ]]; then
    echo "Missing required file: $required" >&2
    exit 1
  fi
done
if ! command -v kathara >/dev/null 2>&1; then
  echo "kathara command not found" >&2
  exit 1
fi
if ! command -v capinfos >/dev/null 2>&1; then
  echo "capinfos command not found (install wireshark-common)" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"

declare -a SWITCHES=("s_it" "s_plc" "s_ot" "s_lsensor")
declare -A SWITCH_PORTS=(
  [s_it]=2
  [s_plc]=3
  [s_ot]=3
  [s_lsensor]=2
)
declare -a CAPTURE_JOBS=()
COMMAND_BACKUP_DIR="$LAB_DIR/.commands.original.overhead"

backup_switch_commands() {
  mkdir -p "$COMMAND_BACKUP_DIR"
  for sw in "${SWITCHES[@]}"; do
    if [[ ! -f "$COMMAND_BACKUP_DIR/${sw}.commands.txt" ]]; then
      cp "$LAB_DIR/$sw/commands.txt" "$COMMAND_BACKUP_DIR/${sw}.commands.txt"
    fi
  done
}

restore_switch_commands() {
  if [[ ! -d "$COMMAND_BACKUP_DIR" ]]; then
    return 0
  fi
  for sw in "${SWITCHES[@]}"; do
    if [[ -f "$COMMAND_BACKUP_DIR/${sw}.commands.txt" ]]; then
      cp "$COMMAND_BACKUP_DIR/${sw}.commands.txt" "$LAB_DIR/$sw/commands.txt"
    fi
  done
  rm -rf "$COMMAND_BACKUP_DIR"
}

cleanup() {
  set +e
  for sw in "${SWITCHES[@]}"; do
    kathara exec -d "$LAB_DIR" "$sw" -- pkill tcpdump >/dev/null 2>&1 || true
  done
  for pid in "${CAPTURE_JOBS[@]:-}"; do
    wait "$pid" >/dev/null 2>&1 || true
  done
  restore_switch_commands
  kathara lclean -d "$LAB_DIR" >/dev/null 2>&1 || true
}
trap cleanup EXIT

clear_shared_captures() {
  rm -f "$LAB_DIR/shared"/s_*_eth*_in.pcap "$LAB_DIR/shared"/s_*_eth*_out.pcap
  rm -f "$LAB_DIR/shared"/*_thumbprints.commands "$LAB_DIR/shared"/pkiota_tables.commands
  rm -rf "$LAB_DIR/shared/certs_export"
}

start_captures() {
  CAPTURE_JOBS=()
  # Mirror of stop_captures: start the EGRESS captures first, so that no
  # packet is recorded entering the switch while its egress tcpdump is not
  # running yet (a fake drop at the start boundary).
  local dir sw p
  for dir in out in; do
    for sw in "${SWITCHES[@]}"; do
      local ports="${SWITCH_PORTS[$sw]}"
      for ((p=0; p<ports; p++)); do
        local out="/shared/${sw}_eth${p}_${dir}.pcap"
        kathara exec -d "$LAB_DIR" "$sw" -- tcpdump -U -Q "$dir" -i "eth${p}" -w "$out" tcp port "$PORT" >/dev/null 2>&1 &
        CAPTURE_JOBS+=("$!")
      done
    done
    if [[ "$dir" == out ]]; then sleep 2; fi
  done
  sleep 3
}

stop_captures() {
  # Stop the INGRESS captures first and give in-flight packets time to exit:
  # killing everything at once records ingress packets whose egress copy the
  # already-dead egress tcpdump never saw, which shows up as a fake drop.
  local sw
  for sw in "${SWITCHES[@]}"; do
    kathara exec -d "$LAB_DIR" "$sw" -- sh -lc "pkill -f 'tcpdump.*Q in' >/dev/null 2>&1 || true" >/dev/null 2>&1 || true
  done
  sleep 2
  for sw in "${SWITCHES[@]}"; do
    kathara exec -d "$LAB_DIR" "$sw" -- pkill tcpdump >/dev/null 2>&1 || true
  done
  sleep 2
  for pid in "${CAPTURE_JOBS[@]}"; do
    wait "$pid" >/dev/null 2>&1 || true
  done
  CAPTURE_JOBS=()
}

copy_if_exists() {
  local src="$1"
  local dst="$2"
  [[ -f "$src" ]] && cp "$src" "$dst"
}

packet_count() {
  local pcap="$1"
  capinfos -M -c "$pcap" 2>/dev/null | awk -F: '/Number of packets/ {gsub(/^[ \t]+/, "", $2); print $2; exit}'
}

# Export the certificates actually used by the running containers (PEM).
export_runtime_certs() {
  local export_dir="$LAB_DIR/shared/certs_export" dev
  rm -rf "$export_dir"
  mkdir -p "$export_dir"
  for dev in plc_server levelsensor_server valve_server; do
    kathara exec -d "$LAB_DIR" "$dev" -- cat /pki/server-cert.pem > "$export_dir/${dev}-server-cert.pem" 2>/dev/null || true
  done
  # The server -> client OPN *response* carries the thumbprint of the CLIENT
  # certificate: without it in the table (default_action=drop) the handshake
  # can never complete. All images embed the same /pki/client-cert.pem, so any
  # container can provide it.
  kathara exec -d "$LAB_DIR" plc_server -- cat /pki/client-cert.pem > "$export_dir/client-cert.pem" 2>/dev/null || true
  local f
  for f in "$export_dir"/*.pem; do
    grep -q -- '-----BEGIN CERTIFICATE-----' "$f" 2>/dev/null || rm -f "$f"
  done
}

program_extraction_thumbprints() {
  local v="$1"
  local run_dir="$2"
  local sw
  local cmds="$LAB_DIR/shared/pkiota_tables.commands"

  if ! pkiota_is_checking_variant "$v"; then
    return 0
  fi

  export_runtime_certs
  local -a certs=()
  local f
  for f in "$LAB_DIR/shared/certs_export"/*.pem; do
    [[ -f "$f" ]] && certs+=("$f")
  done
  if [[ "${#certs[@]}" -eq 0 ]]; then
    echo "No MOTRA certificate available; did you rebuild wrapper images?" >&2
    return 1
  fi

  local -a targs=(--clear)
  local sender_args
  sender_args="$(pkiota_sender_args "$v")"
  [[ -n "$sender_args" ]] && targs+=("$sender_args")
  pkiota_table_commands "${targs[@]}" "${certs[@]}" > "$cmds" || return 1
  cp "$cmds" "$run_dir/pkiota_tables.commands"
  for sw in "${SWITCHES[@]}"; do
    pkiota_apply_commands "$LAB_DIR" "$sw" "$cmds" /shared/pkiota_tables.commands "$run_dir/${sw}_thumbprints.log" || {
      echo "Table programming failed on $sw (see $run_dir/${sw}_thumbprints.log)" >&2
      return 1
    }
    pkiota_verify_tables "$LAB_DIR" "$sw" "$cmds" "$run_dir/${sw}_thumbprints.log" || return 1
  done
}

# Certificates baked into the images (/pki): the tables can then be complete
# already in commands.txt, i.e. for the channels the clients open at boot.
image_certificates() {
  local dir="$1" dev img
  for dev in plc_server levelsensor_server valve_server; do
    img="$(awk -F'"' -v d="$dev" '$0 ~ "^"d"\\[image\\]=" {print $2}' "$LAB_DIR/lab.conf")"
    [[ -n "$img" ]] || continue
    docker run --rm --entrypoint cat "$img" /pki/server-cert.pem > "$dir/${dev}-server-cert.pem" 2>/dev/null || rm -f "$dir/${dev}-server-cert.pem"
    docker run --rm --entrypoint cat "$img" /pki/client-cert.pem > "$dir/${dev}-client-cert.pem" 2>/dev/null || rm -f "$dir/${dev}-client-cert.pem"
  done
  compgen -G "$dir/*.pem" >/dev/null
}

write_variant_commands() {
  local v="$1"
  local sw thumb
  local thumb_file="$LAB_DIR/shared/motra-server-thumbprints.txt"
  local boot_cmds="" cert_dir

  backup_switch_commands
  if pkiota_is_checking_variant "$v"; then
    cert_dir="$(mktemp -d)"
    if image_certificates "$cert_dir"; then
      boot_cmds="$(mktemp)"
      local -a targs=()
      local sender_args
      sender_args="$(pkiota_sender_args "$v")"
      [[ -n "$sender_args" ]] && targs+=("$sender_args")
      pkiota_table_commands "${targs[@]}" "$cert_dir"/*.pem | grep '^table_add' > "$boot_cmds" || { rm -rf "$cert_dir" "$boot_cmds"; return 1; }
    elif [[ -n "$(pkiota_sender_args "$v")" ]]; then
      echo "WARNING: no certificate readable from the images: sender certificate tables empty until programmed after boot" >&2
    fi
    rm -rf "$cert_dir"
  fi
  for sw in "${SWITCHES[@]}"; do
    grep -v -E -e "$PKIOTA_CERT_TABLES_RE" -e '^EOF[[:space:]]*$' "$COMMAND_BACKUP_DIR/${sw}.commands.txt" > "$LAB_DIR/$sw/commands.txt"
    if [[ -n "$boot_cmds" ]]; then
      cat "$boot_cmds" >> "$LAB_DIR/$sw/commands.txt"
    elif pkiota_is_checking_variant "$v" && [[ -s "$thumb_file" ]]; then
      while IFS= read -r thumb; do
        [[ "$thumb" =~ ^0x[0-9a-f]{40}$ ]] || continue
        echo "table_add thumbprint_table NoAction $thumb =>" >> "$LAB_DIR/$sw/commands.txt"
      done < "$thumb_file"
    fi
  done
  [[ -n "$boot_cmds" ]] && rm -f "$boot_cmds"
  return 0
}

write_metadata() {
  local metadata_file="$1"
  local run_index="$2"
  local v="$3"
  local started="$4"
  local finished="$5"
  {
    echo "run_index=$run_index"
    echo "variant=$v"
    echo "started_at=$started"
    echo "finished_at=$finished"
    echo "lab_dir=$LAB_DIR"
    echo "duration_sec=$DURATION_SEC"
    echo "warmup_sec=$WARMUP_SEC"
    echo "start_timeout_sec=$START_TIMEOUT_SEC"
    echo "port=$PORT"
    echo "p4_image=$(pkiota_p4_image_id)"
    echo "switch_log_level=$(pkiota_switch_log_level "$LAB_DIR")"
    for sw in "${SWITCHES[@]}"; do
      for f in "$OUT_DIR/run_$(printf '%02d' "$run_index")/$v"/${sw}_eth*_in.pcap; do
        [[ -f "$f" ]] || continue
        echo "$(basename "$f" .pcap)_packets=$(packet_count "$f")"
      done
      for f in "$OUT_DIR/run_$(printf '%02d' "$run_index")/$v"/${sw}_eth*_out.pcap; do
        [[ -f "$f" ]] || continue
        echo "$(basename "$f" .pcap)_packets=$(packet_count "$f")"
      done
    done
  } > "$metadata_file"
}

sleep_with_progress() {
  local seconds="$1"
  local elapsed=0
  while (( elapsed < seconds )); do
    sleep 5
    elapsed=$((elapsed + 5))
    if (( elapsed % 60 == 0 || elapsed == seconds )); then
      echo "  capture running... ${elapsed}/${seconds}s"
    fi
  done
}

set_variant() {
  local v="$1"
  "$LAB_DIR/set_p4_variant.sh" "$v" >/dev/null
}

OPCUA_SERVERS=(plc_server levelsensor_server valve_server)
declare -A OPCUA_SERVER_IPS=(
  [plc_server]="10.10.20.11"
  [levelsensor_server]="10.10.30.12"
  [valve_server]="10.10.30.13"
)

wait_for_opcua_servers() {
  local dev ip deadline
  deadline=$((SECONDS + START_TIMEOUT_SEC))
  for dev in "${OPCUA_SERVERS[@]}"; do
    ip="${OPCUA_SERVER_IPS[$dev]}"
    while true; do
      # NOTE: never pass a bare `-c` token to kathara exec: the Nuitka-packaged
      # kathara binary intercepts it ("program tried to call itself with '-c'").
      # Wrap in `sh -lc` so kathara only sees -lc plus one string argument.
      if kathara exec -d "$LAB_DIR" plc_logic -- sh -lc \
        "python3 -c \"import socket; socket.create_connection(('$ip', $PORT), timeout=2).close()\"" >/dev/null 2>&1; then
        break
      fi
      if (( SECONDS >= deadline )); then
        echo "Server $dev ($ip:$PORT) not listening; check /shared/${dev}.log in the lab" >&2
        return 1
      fi
      sleep 3
    done
  done
}

OPCUA_CLIENTS=(headunit_dashboard plc_historian plc_logic water_tank_simulation)

# Restart the clients (their /start_app.sh stops the running instance): each
# opens new secure channels at start. Restarting the servers does not work:
# the MOTRA clients do not notice a server restart (no status change handler
# on their subscriptions) and never reconnect.
restart_opcua_clients() {
  local dev
  for dev in "${OPCUA_CLIENTS[@]}"; do
    kathara exec -d "$LAB_DIR" "$dev" -- sh -lc \
      "nohup /start_app.sh >> /shared/${dev}.log 2>&1 &" \
      >/dev/null 2>&1 || true
  done
  sleep 5
}

run_variant_once() {
  local run_index="$1"
  local v="$2"
  local run_dir started finished startup_log lstart_rc
  run_dir="$OUT_DIR/run_$(printf '%02d' "$run_index")/$v"
  mkdir -p "$run_dir"
  startup_log="$run_dir/kathara_lstart.log"

  set_variant "$v" || return 1
  write_variant_commands "$v" || return 1
  for sw in "${SWITCHES[@]}"; do
    copy_if_exists "$LAB_DIR/$sw/commands.txt" "$run_dir/${sw}_commands.txt"
  done
  clear_shared_captures

  started="$(date -Iseconds)"
  kathara lclean -d "$LAB_DIR" >/dev/null 2>&1 || true
  set +e
  timeout "${START_TIMEOUT_SEC}s" kathara lstart -d "$LAB_DIR" --noterminals >"$startup_log" 2>&1
  lstart_rc=$?
  set -e
  if [[ "$lstart_rc" -ne 0 ]]; then
    echo "kathara lstart failed for run=$run_index variant=$v" >&2
    if [[ "$lstart_rc" -eq 124 ]]; then
      echo "kathara lstart timed out after ${START_TIMEOUT_SEC}s" >&2
    fi
    echo "Inspect startup log: $startup_log" >&2
    tail -n 80 "$startup_log" >&2 || true
    return 1
  fi
  echo "  waiting for OPC UA servers to listen (tcp/$PORT)"
  if ! wait_for_opcua_servers; then
    echo "OPC UA servers did not come up for run=$run_index variant=$v" >&2
    return 1
  fi

  echo "  programming extraction thumbprints if needed"
  program_extraction_thumbprints "$v" "$run_dir" || return 1

  echo "  starting captures on 4 switches (tcp/$PORT)"
  start_captures
  host_load_monitor_start "$run_dir/host_load.txt"
  if (( WARMUP_SEC > 0 )); then
    echo "  warmup ${WARMUP_SEC}s during capture"
    sleep "$WARMUP_SEC"
  fi

  # Certificates cross the wire only during OpenSecureChannel. The clients
  # connected at boot, before the capture started: restart them so that fresh
  # OPN handshakes with certificates happen INSIDE the capture window.
  echo "  restarting OPC UA clients to force OPN handshakes inside the capture"
  restart_opcua_clients

  sleep_with_progress "$DURATION_SEC"
  host_load_monitor_stop
  echo "  stopping captures"
  stop_captures
  kathara lclean -d "$LAB_DIR" >/dev/null
  finished="$(date -Iseconds)"

  for sw in "${SWITCHES[@]}"; do
    copy_if_exists "$LAB_DIR/shared/${sw}.log" "$run_dir/${sw}.log"
    for f in "$LAB_DIR/shared"/${sw}_eth*_in.pcap; do
      [[ -f "$f" ]] || continue
      cp "$f" "$run_dir/$(basename "$f")"
    done
    for f in "$LAB_DIR/shared"/${sw}_eth*_out.pcap; do
      [[ -f "$f" ]] || continue
      cp "$f" "$run_dir/$(basename "$f")"
    done
  done

  write_metadata "$run_dir/metadata.env" "$run_index" "$v" "$started" "$finished"

  # tcpdump writes a 24-byte header immediately, so file size alone passes on
  # empty captures: require actual packets.
  local found=0 pkts
  for f in "$run_dir"/s_*_eth*_in.pcap "$run_dir"/s_*_eth*_out.pcap; do
    [[ -f "$f" ]] || continue
    pkts="$(packet_count "$f")"
    if [[ "$pkts" =~ ^[0-9]+$ && "$pkts" -gt 0 ]]; then
      found=1
      break
    fi
  done
  if [[ "$found" -ne 1 ]]; then
    echo "No OPC UA packets captured for run=$run_index variant=$v" >&2
    echo "Check the app logs copied from /shared (e.g. plc_server.log, plc_logic.log)" >&2
    ls -la "$LAB_DIR/shared" >&2 || true
    return 1
  fi
}

echo "Running MOTRA overhead collection"
echo "lab_dir=$LAB_DIR"
echo "out_dir=$OUT_DIR"
echo "runs=$RUNS variant=$VARIANT expanded=${VARIANTS_TO_RUN[*]} duration=${DURATION_SEC}s warmup=${WARMUP_SEC}s start_timeout=${START_TIMEOUT_SEC}s"

FAILED_RUNS=()
for ((i=FIRST_RUN; i<=RUNS; i++)); do
  for variant in "${VARIANTS_TO_RUN[@]}"; do
    echo "[run $i/$RUNS] variant=$variant"
    # host_gated_unit runs each variant in a subshell, so a fatal error inside
    # run_variant_once (e.g. an unbound variable under `set -u`, which can
    # surface on a different OS / bash version) aborts only this variant, not
    # the whole multi-hour campaign. With HOST_IDLE_MAX_BUSY it also waits for
    # an idle host and repeats a unit measured while other jobs ran.
    unit_rc=0
    host_gated_unit "$OUT_DIR/run_$(printf '%02d' "$i")/$variant" run_variant_once "$i" "$variant" || unit_rc=$?
    if [[ "$unit_rc" -ne 0 ]]; then
      FAILED_RUNS+=("run=$i variant=$variant")
      echo "FAILED: run=$i variant=$variant$([[ "$unit_rc" -eq 2 ]] && echo " (host busy with other jobs)") (continuing with next run)" >&2
      kathara lclean -d "$LAB_DIR" >/dev/null 2>&1 || true
    fi
  done
done

echo "Collection completed."
echo "Output directory: $OUT_DIR"
if [[ "${#FAILED_RUNS[@]}" -gt 0 ]]; then
  printf '%s\n' "${FAILED_RUNS[@]}" > "$OUT_DIR/failed_runs.txt"
  echo "WARNING: ${#FAILED_RUNS[@]} run(s) failed (see $OUT_DIR/failed_runs.txt):" >&2
  printf '  %s\n' "${FAILED_RUNS[@]}" >&2
  exit 1
fi
echo "Next step:"
echo "  python3 \"$LAB_DIR/analyze_motra_overhead.py\" --input-dir \"$OUT_DIR\" --require-extraction-opn-cert --skip-start-sec 1"

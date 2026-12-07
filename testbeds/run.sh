#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Run all overhead campaigns and formal checks.

Usage:
  run.sh [options]

Options:
  --root DIR                Project root (default: parent of this script)
  --results-dir DIR         Output directory for campaigns/logs (default: <root>/tests/TESTBEDS)
  --profile NAME            main | short | smoke (default: main)
                            short: 3 runs x 1200 s per variant (MOTRA, OTSEC),
                            Maynard 3 real-time replays of the first 1200 s of
                            the traces, cert-size N=5 x 1024..4096 bit at MTU
                            1500 and 9000
  --variants SPEC           P4 variants of every campaign: all (the six:
                            ip_forward opcua_forward extraction extraction_v2
                            sender_check sender_check_v2) | v1 | v2 | comma
                            separated list
                            (default: all)
  --tag NAME                Output suffix tag (default: profile name)
  --status-only             Print runtime/results status and exit
  --tcpreplay-image IMG     Image for Maynard replay hosts (default: loriringhio97/tcpreplay:v1)
  --asyncua-image IMG       Image for 1client_1server hosts (default: loriringhio97/asyncua:v1)
  --wireshark-image IMG     Accepted for compatibility; no lab uses a wireshark device
  --set-lab-images          Rewrite lab.conf image refs for Maynard + 1client_1server

  --skip-preflight          Skip tool/version checks
  --skip-clean              Skip preventive kathara lclean on all labs
  --skip-pull               Skip docker pull of common images
  --build-motra             Build MOTRA wrapper images locally
  --build-otsec             Build OTSEC images locally
  --skip-build-motra        Skip MOTRA wrapper image build
  --skip-build-otsec        Skip OTSEC certificate/image build
  --skip-maynard            Skip Maynard campaign
  --skip-motra              Skip MOTRA campaign
  --skip-otsec              Skip OTSEC campaign
  --skip-cert-size          Skip 1client_1server cert-size campaign
  --skip-formal             Skip formal verification runs
  --formal-timeout SEC      Per-configuration Tamarin timeout (default: 3600)
  --strict-quality          Fail a campaign if its analyzer quality gate fails
                            (always on for --profile smoke; use for paper runs)
  --host-idle-max-busy PCT  Measure only on an idle host: every capture unit
                            waits until the other jobs (the host CPUs busy
                            outside the Kathara containers) stay at or below
                            PCT % for 5 minutes, and is measured again if they
                            exceed it during the capture (lib_host_load.sh;
                            use on a shared host, e.g. 5). Every unit records
                            the host load in host_load.txt in any case.

  --maynard-runs N          Override Maynard --runs
  --maynard-timeout SEC     Override Maynard --timeout
  --maynard-start-timeout SEC
                            Override Maynard --start-timeout
  --maynard-duration SEC    Override Maynard --duration-sec (0 waits for full replay)
  --maynard-replay-window SEC
                            Override Maynard --replay-window (0 = whole trace)
  --motra-runs N            Override MOTRA --runs
  --motra-duration SEC      Override MOTRA --duration-sec
  --otsec-runs N            Override OTSEC --runs
  --otsec-duration SEC      Override OTSEC --duration-sec
  --cert-runs N             Override cert-size --runs
  --cert-sessions N         Override cert-size --sessions
  --cert-timeout SEC        Override cert-size --session-timeout
  --cert-key-bits CSV       Override cert-size --key-bits-list
  --cert-mtu CSV            Cert-size MTU(s); one campaign per MTU, suffixed _mtuN
                            when more than one (default: 9000; short: 1500,9000)
  --cert-keygen-timeout SEC Override cert-size --keygen-timeout

  -h, --help                Show this help

Examples:
  ./testbeds/run.sh --profile smoke --tag smoke_ci
  ./testbeds/run.sh --profile smoke --set-lab-images \
    --tcpreplay-image myuser/tcpreplay:v1 \
    --asyncua-image myuser/asyncua:v1
  ./testbeds/run.sh --profile main --skip-formal
  ./testbeds/run.sh --status-only
EOF
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
RESULTS_DIR=""
PROFILE="main"
TAG=""
STATUS_ONLY=0

DO_PREFLIGHT=1
DO_CLEAN=1
DO_PULL=1
DO_BUILD_MOTRA=0
DO_BUILD_OTSEC=0
DO_MAYNARD=1
DO_MOTRA=1
DO_OTSEC=1
DO_CERT=1
DO_FORMAL=1
FORMAL_TIMEOUT=3600
VARIANTS_SPEC="all"
DO_SET_LAB_IMAGES=0
DO_STRICT_QUALITY=0
HOST_IDLE_MAX_BUSY="${HOST_IDLE_MAX_BUSY:-}"

TCPREPLAY_IMAGE="loriringhio97/tcpreplay:v1"
ASYNCUA_IMAGE="loriringhio97/asyncua:v1"
WIRESHARK_IMAGE="lscr.io/linuxserver/wireshark"

MAYNARD_RUNS=""
MAYNARD_TIMEOUT=""
MAYNARD_START_TIMEOUT=""
MAYNARD_DURATION=""
MAYNARD_REPLAY_WINDOW=""
MOTRA_RUNS=""
MOTRA_DURATION=""
OTSEC_RUNS=""
OTSEC_DURATION=""
CERT_RUNS=""
CERT_SESSIONS=""
CERT_TIMEOUT=""
CERT_KEY_BITS=""
CERT_KEYGEN_TIMEOUT=""
CERT_MTUS=""

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

require_file() {
  local path="$1"
  if [[ ! -f "$path" ]]; then
    echo "Missing required file: $path" >&2
    exit 1
  fi
}

require_dir() {
  local path="$1"
  if [[ ! -d "$path" ]]; then
    echo "Missing required directory: $path" >&2
    exit 1
  fi
}

is_number() {
  [[ "$1" =~ ^[0-9]+$ ]]
}

set_profile_defaults() {
  case "$PROFILE" in
    main)
      MAYNARD_RUNS="${MAYNARD_RUNS:-10}"
      MAYNARD_TIMEOUT="${MAYNARD_TIMEOUT:-21600}"
      MAYNARD_START_TIMEOUT="${MAYNARD_START_TIMEOUT:-300}"
      MAYNARD_DURATION="${MAYNARD_DURATION:-0}"
      MAYNARD_REPLAY_WINDOW="${MAYNARD_REPLAY_WINDOW:-0}"
      MOTRA_RUNS="${MOTRA_RUNS:-3}"
      MOTRA_DURATION="${MOTRA_DURATION:-14400}"
      OTSEC_RUNS="${OTSEC_RUNS:-3}"
      OTSEC_DURATION="${OTSEC_DURATION:-14400}"
      CERT_RUNS="${CERT_RUNS:-3}"
      CERT_SESSIONS="${CERT_SESSIONS:-30}"
      CERT_TIMEOUT="${CERT_TIMEOUT:-60}"
      CERT_KEY_BITS="${CERT_KEY_BITS:-1024,2048,3072,4096}"
      CERT_KEYGEN_TIMEOUT="${CERT_KEYGEN_TIMEOUT:-300}"
      CERT_MTUS="${CERT_MTUS:-9000}"
      ;;
    short)
      # Maynard: real-time replay of the packets of the first 1200 s of each
      # trace (the first OPN round, at 132 s); identical ingress every run.
      MAYNARD_RUNS="${MAYNARD_RUNS:-3}"
      MAYNARD_TIMEOUT="${MAYNARD_TIMEOUT:-3600}"
      MAYNARD_START_TIMEOUT="${MAYNARD_START_TIMEOUT:-300}"
      MAYNARD_DURATION="${MAYNARD_DURATION:-0}"
      MAYNARD_REPLAY_WINDOW="${MAYNARD_REPLAY_WINDOW:-1200}"
      MOTRA_RUNS="${MOTRA_RUNS:-3}"
      MOTRA_DURATION="${MOTRA_DURATION:-1200}"
      OTSEC_RUNS="${OTSEC_RUNS:-3}"
      OTSEC_DURATION="${OTSEC_DURATION:-1200}"
      CERT_RUNS="${CERT_RUNS:-5}"
      CERT_SESSIONS="${CERT_SESSIONS:-30}"
      CERT_TIMEOUT="${CERT_TIMEOUT:-60}"
      CERT_KEY_BITS="${CERT_KEY_BITS:-1024,2048,3072,4096}"
      CERT_KEYGEN_TIMEOUT="${CERT_KEYGEN_TIMEOUT:-300}"
      CERT_MTUS="${CERT_MTUS:-1500,9000}"
      ;;
    smoke)
      MAYNARD_RUNS="${MAYNARD_RUNS:-1}"
      MAYNARD_TIMEOUT="${MAYNARD_TIMEOUT:-1800}"
      MAYNARD_START_TIMEOUT="${MAYNARD_START_TIMEOUT:-120}"
      MAYNARD_DURATION="${MAYNARD_DURATION:-300}"
      MAYNARD_REPLAY_WINDOW="${MAYNARD_REPLAY_WINDOW:-0}"
      MOTRA_RUNS="${MOTRA_RUNS:-1}"
      MOTRA_DURATION="${MOTRA_DURATION:-120}"
      OTSEC_RUNS="${OTSEC_RUNS:-1}"
      OTSEC_DURATION="${OTSEC_DURATION:-120}"
      CERT_RUNS="${CERT_RUNS:-1}"
      CERT_SESSIONS="${CERT_SESSIONS:-5}"
      CERT_TIMEOUT="${CERT_TIMEOUT:-40}"
      CERT_KEY_BITS="${CERT_KEY_BITS:-2048}"
      CERT_KEYGEN_TIMEOUT="${CERT_KEYGEN_TIMEOUT:-120}"
      CERT_MTUS="${CERT_MTUS:-9000}"
      ;;
    *)
      echo "Invalid --profile value: $PROFILE (expected: main|short|smoke)" >&2
      exit 1
      ;;
  esac
}

print_status() {
  local labs=(
    "$ROOT_DIR/testbeds/Maynard"
    "$ROOT_DIR/testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4"
    "$ROOT_DIR/testbeds/ot-security-testbed/kathara-otsec-p4"
    "$ROOT_DIR/testbeds/1client_1server"
  )

  log "Kathara runtime status"
  for lab in "${labs[@]}"; do
    local out
    out="$(kathara linfo -d "$lab" 2>&1 || true)"
    if echo "$out" | grep -q "No Devices Found"; then
      echo "  - $lab: stopped"
    elif echo "$out" | grep -q "DockerDaemonConnectionError"; then
      echo "  - $lab: docker-unavailable (cannot query runtime)"
    else
      echo "  - $lab: check output below"
      echo "$out" | sed 's/^/      /'
    fi
  done

  log "Campaign reports in $RESULTS_DIR"
  local f found=0
  for f in "$RESULTS_DIR"/*_overhead_*/report.md; do
    [[ -f "$f" ]] || continue
    found=1
    echo "  - $f"
  done
  [[ "$found" -eq 1 ]] || echo "  - none"

  if [[ -d "$RESULTS_DIR" ]]; then
    log "Result directories in $RESULTS_DIR"
    find "$RESULTS_DIR" -maxdepth 1 -mindepth 1 -type d | sort | sed 's/^/  - /'
  else
    log "Results directory does not exist yet: $RESULTS_DIR"
  fi
}

run_preflight() {
  local missing=0
  # tamarin-prover / maude are needed ONLY for the formal step. Requiring them
  # unconditionally blocked testbed-only runs (--skip-formal) on hosts without
  # Tamarin installed.
  local cmds=(docker kathara python3 openssl capinfos)
  if [[ "$DO_FORMAL" -eq 1 ]]; then
    cmds+=(tamarin-prover maude)
  fi
  log "Preflight toolchain checks"
  for c in "${cmds[@]}"; do
    if command -v "$c" >/dev/null 2>&1; then
      echo "  - $c: $(command -v "$c")"
    else
      echo "  - $c: MISSING"
      missing=1
    fi
  done
  if [[ "$missing" -ne 0 ]]; then
    echo "Missing required command(s). Install them before running campaigns." >&2
    exit 1
  fi

  docker version >/dev/null
  kathara --version

  if [[ "$DO_FORMAL" -eq 1 ]]; then
    tamarin-prover --version
    maude --version
    local maude_version
    maude_version="$(maude --version 2>/dev/null | awk 'NR==1 {print $1}')"
    if [[ "$maude_version" == "3.2" ]]; then
      echo "WARNING: maude 3.2 is reported as unsupported by tamarin-prover checks." >&2
      echo "         Prefer one of: 2.7.1, 3.0, 3.1, 3.2.1, 3.2.2, 3.3, 3.3.1, 3.4, 3.5" >&2
    fi
  fi
}

run_clean() {
  local labs=(
    "$ROOT_DIR/testbeds/Maynard"
    "$ROOT_DIR/testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4"
    "$ROOT_DIR/testbeds/ot-security-testbed/kathara-otsec-p4"
    "$ROOT_DIR/testbeds/1client_1server"
  )
  log "Preventive cleanup (kathara lclean)"
  for lab in "${labs[@]}"; do
    echo "  - $lab"
    kathara lclean -d "$lab" >/dev/null 2>&1 || true
  done
}

run_pull_common_images() {
  local imgs=()
  local lab_conf
  local -a lab_imgs
  if [[ "$DO_MAYNARD" -eq 1 ]]; then
    lab_conf="$ROOT_DIR/testbeds/Maynard/lab.conf"
    mapfile -t lab_imgs < <(extract_lab_images "$lab_conf")
    imgs+=("${lab_imgs[@]}")
  fi
  if [[ "$DO_MOTRA" -eq 1 ]]; then
    lab_conf="$ROOT_DIR/testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4/lab.conf"
    mapfile -t lab_imgs < <(extract_lab_images "$lab_conf")
    imgs+=("${lab_imgs[@]}")
  fi
  if [[ "$DO_OTSEC" -eq 1 ]]; then
    lab_conf="$ROOT_DIR/testbeds/ot-security-testbed/kathara-otsec-p4/lab.conf"
    mapfile -t lab_imgs < <(extract_lab_images "$lab_conf")
    imgs+=("${lab_imgs[@]}")
  fi
  if [[ "$DO_CERT" -eq 1 ]]; then
    lab_conf="$ROOT_DIR/testbeds/1client_1server/lab.conf"
    mapfile -t lab_imgs < <(extract_lab_images "$lab_conf")
    imgs+=("${lab_imgs[@]}")
  fi

  local unique_imgs=()
  local img seen existing
  for img in "${imgs[@]}"; do
    seen=0
    for existing in "${unique_imgs[@]:-}"; do
      if [[ "$existing" == "$img" ]]; then
        seen=1
        break
      fi
    done
    if [[ "$seen" -eq 0 ]]; then
      unique_imgs+=("$img")
    fi
  done

  log "Ensuring common images are available"
  for img in "${unique_imgs[@]}"; do
    if docker image inspect "$img" >/dev/null 2>&1; then
      echo "  - OK local: $img"
      continue
    fi
    case "$img" in
      dashboard:kathara-net|plc-server:kathara-net|historian:kathara-net|plc-logic:kathara-net|levelsensor-server:kathara-net|water-tank-simulation:kathara-net|valve-server:kathara-net|telegraf:kathara-net|influxdb:kathara-net|chronograf:kathara-net|kapacitor:kathara-net|ot-*:kathara-net)
        echo "  - local build expected: $img"
        continue
        ;;
    esac
    echo "  - pulling: $img"
    docker pull "$img"
  done
}

extract_lab_images() {
  local lab_conf="$1"
  # commented devices (e.g. "# wireshark[image]=...") are not part of the lab
  awk -F'"' '/^[[:space:]]*#/ {next} /\[image\]=/ {print $2}' "$lab_conf" | sed '/^$/d' | sort -u
}

ensure_image_available() {
  local image="$1"
  if docker image inspect "$image" >/dev/null 2>&1; then
    return 0
  fi
  if docker pull "$image" >/dev/null 2>&1; then
    return 0
  fi
  return 1
}

check_lab_images() {
  local lab_name="$1"
  local lab_conf="$2"
  local missing=0

  log "Checking container images for $lab_name ($lab_conf)"
  mapfile -t imgs < <(extract_lab_images "$lab_conf")
  local img
  for img in "${imgs[@]}"; do
    if ensure_image_available "$img"; then
      echo "  - OK: $img"
    else
      echo "  - MISSING (local + Docker Hub): $img" >&2
      missing=1
    fi
  done

  if [[ "$missing" -ne 0 ]]; then
    return 1
  fi
}

run_check_required_images() {
  local failed=0

  if [[ "$DO_MAYNARD" -eq 1 ]]; then
    check_lab_images "Maynard" "$ROOT_DIR/testbeds/Maynard/lab.conf" || failed=1
  fi
  if [[ "$DO_MOTRA" -eq 1 ]]; then
    check_lab_images "MOTRA" "$ROOT_DIR/testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4/lab.conf" || failed=1
  fi
  if [[ "$DO_OTSEC" -eq 1 ]]; then
    check_lab_images "OTSEC" "$ROOT_DIR/testbeds/ot-security-testbed/kathara-otsec-p4/lab.conf" || failed=1
  fi
  if [[ "$DO_CERT" -eq 1 ]]; then
    check_lab_images "1client_1server" "$ROOT_DIR/testbeds/1client_1server/lab.conf" || failed=1
  fi

  if [[ "$failed" -ne 0 ]]; then
    echo "One or more required images are missing. Push/pull them or enable local build flags." >&2
    return 1
  fi
}

run_set_lab_images() {
  local script="$ROOT_DIR/testbeds/set_lab_images.sh"
  require_file "$script"
  log "Applying custom lab image refs (Maynard + 1client_1server)"
  "$script" \
    --root "$ROOT_DIR" \
    --tcpreplay-image "$TCPREPLAY_IMAGE" \
    --asyncua-image "$ASYNCUA_IMAGE"
}

run_build_motra() {
  local d="$ROOT_DIR/testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4"
  local base_imgs=(
    "loriringhio97/motra-dashboard-kathara-net:v1"
    "loriringhio97/motra-plc-server-kathara-net:v1"
    "loriringhio97/motra-historian-kathara-net:v1"
    "loriringhio97/motra-plc-logic-kathara-net:v1"
    "loriringhio97/motra-levelsensor-server-kathara-net:v1"
    "loriringhio97/motra-water-tank-simulation-kathara-net:v1"
    "loriringhio97/motra-valve-server-kathara-net:v1"
  )

  log "Checking MOTRA base images"
  local missing=()
  local img
  for img in "${base_imgs[@]}"; do
    if ! ensure_image_available "$img"; then
      missing+=("$img")
    fi
  done
  if [[ "${#missing[@]}" -gt 0 ]]; then
    echo "WARNING: Missing MOTRA base image(s):" >&2
    for img in "${missing[@]}"; do
      echo "  - $img" >&2
    done
    echo "MOTRA wrapper build would fail without these base images." >&2
    echo "Build/pull base images first, or drop --build-motra." >&2
    return 1
  fi

  log "Building MOTRA wrapper images"
  (
    cd "$d"
    ./build_kathara_images.sh
  )
}

run_build_otsec() {
  local cert_d="$ROOT_DIR/testbeds/ot-security-testbed/certificates"
  local lab_d="$ROOT_DIR/testbeds/ot-security-testbed/kathara-otsec-p4"
  log "Generating OTSEC certificates"
  (
    cd "$cert_d"
    ./create-certs.sh
  )
  log "Building OTSEC images"
  (
    cd "$lab_d"
    ./build_kathara_images.sh
  )
}

# Exit status of a campaign: the runner's if it failed, else the analyzer's.
# Checked explicitly: campaigns run under `if !` (run_campaign_step), where bash
# ignores errexit even inside a `set -e` subshell, so a failed runner would
# otherwise be masked by a successful analyzer.
campaign_rc() {
  local rrc="$1" arc="$2"
  if [[ "$rrc" -ne 0 ]]; then
    echo "Campaign runner failed (rc=$rrc); analyzer rc=$arc" >&2
    return "$rrc"
  fi
  return "$arc"
}

run_maynard_campaign() {
  local out="$RESULTS_DIR/maynard_overhead_${TAG}"
  # Replay testbed: identical traffic every run, so any unmatched packet is a
  # real drop (no capture-boundary tolerance).
  local -a quality_args=(--require-same-ingress --max-drop-pct 0)
  if [[ "$PROFILE" == "smoke" || "$DO_STRICT_QUALITY" -eq 1 ]]; then
    quality_args+=(--fail-on-quality)
  fi
  log "Running Maynard campaign -> $out"
  (
    cd "$ROOT_DIR/testbeds/Maynard"
    rrc=0; arc=0
    ./run_maynard_overhead.sh \
      --runs "$MAYNARD_RUNS" \
      --variant "$VARIANTS_SPEC" \
      --start-timeout "$MAYNARD_START_TIMEOUT" \
      --timeout "$MAYNARD_TIMEOUT" \
      --duration-sec "$MAYNARD_DURATION" \
      --replay-window "$MAYNARD_REPLAY_WINDOW" \
      --out-dir "$out" || rrc=$?
    python3 ./analyze_maynard_overhead.py \
      --input-dir "$out" \
      --output-dir "$out" \
      "${quality_args[@]}" || arc=$?
    campaign_rc "$rrc" "$arc"
  )
}

run_motra_campaign() {
  local out="$RESULTS_DIR/motra_overhead_${TAG}"
  # live traffic: ignore the first second, while the tcpdumps start
  local -a quality_args=(--require-extraction-opn-cert --skip-start-sec 1)
  if [[ "$PROFILE" == "smoke" || "$DO_STRICT_QUALITY" -eq 1 ]]; then
    quality_args+=(--fail-on-quality)
  fi
  log "Running MOTRA campaign -> $out"
  (
    cd "$ROOT_DIR/testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4"
    rrc=0; arc=0
    ./run_motra_overhead.sh \
      --runs "$MOTRA_RUNS" \
      --variant "$VARIANTS_SPEC" \
      --duration-sec "$MOTRA_DURATION" \
      --warmup-sec 30 \
      --out-dir "$out" || rrc=$?
    python3 ./analyze_motra_overhead.py \
      --input-dir "$out" \
      --output-dir "$out" \
      "${quality_args[@]}" || arc=$?
    campaign_rc "$rrc" "$arc"
  )
}

run_otsec_campaign() {
  local out="$RESULTS_DIR/otsec_overhead_${TAG}"
  # live traffic: ignore the first second, while the tcpdumps start
  local -a quality_args=(--require-extraction-opn-cert --skip-start-sec 1)
  if [[ "$PROFILE" == "smoke" || "$DO_STRICT_QUALITY" -eq 1 ]]; then
    quality_args+=(--fail-on-quality)
  fi
  log "Running OTSEC campaign -> $out"
  (
    cd "$ROOT_DIR/testbeds/ot-security-testbed/kathara-otsec-p4"
    rrc=0; arc=0
    ./run_otsec_overhead.sh \
      --runs "$OTSEC_RUNS" \
      --variant "$VARIANTS_SPEC" \
      --duration-sec "$OTSEC_DURATION" \
      --warmup-sec 30 \
      --stimulate \
      --diagnostics on-failure \
      --out-dir "$out" || rrc=$?
    python3 ./analyze_otsec_overhead.py \
      --input-dir "$out" \
      --output-dir "$out" \
      "${quality_args[@]}" || arc=$?
    campaign_rc "$rrc" "$arc"
  )
}

run_cert_campaign() {
  local -a mtus
  IFS=',' read -r -a mtus <<< "$CERT_MTUS"
  local mtu rc=0
  for mtu in "${mtus[@]}"; do
    local out="$RESULTS_DIR/cert_size_overhead_${TAG}"
    [[ "${#mtus[@]}" -gt 1 ]] && out="${out}_mtu${mtu}"
    run_cert_campaign_mtu "$mtu" "$out" || rc=$?
  done
  return "$rc"
}

run_cert_campaign_mtu() {
  local mtu="$1" out="$2"
  # Session-based testbed: captures start before and stop after the sessions,
  # so any unmatched packet is a real drop (no capture-boundary tolerance).
  local -a quality_args=(--require-extraction-opn-cert --max-drop-pct 0)
  if [[ "$PROFILE" == "smoke" || "$DO_STRICT_QUALITY" -eq 1 ]]; then
    quality_args+=(--fail-on-quality)
  fi
  log "Running 1client_1server cert-size campaign (MTU $mtu) -> $out"
  (
    cd "$ROOT_DIR/testbeds/1client_1server"
    rrc=0; arc=0
    ./run_cert_size_overhead.sh \
      --runs "$CERT_RUNS" \
      --variant "$VARIANTS_SPEC" \
      --key-bits-list "$CERT_KEY_BITS" \
      --sessions "$CERT_SESSIONS" \
      --session-timeout "$CERT_TIMEOUT" \
      --keygen-timeout "$CERT_KEYGEN_TIMEOUT" \
      --warmup-sec 20 \
      --mtu "$mtu" \
      --out-dir "$out" || rrc=$?
    python3 ./analyze_cert_size_overhead.py \
      --input-dir "$out" \
      --output-dir "$out" \
      "${quality_args[@]}" || arc=$?
    campaign_rc "$rrc" "$arc"
  )
}

run_formal_checks() {
  local out_dir="$RESULTS_DIR/formal"
  local formal_dir="$ROOT_DIR/formal_verification/pk-iota"

  log "Running formal verification (all Tamarin configurations) -> $out_dir"
  # run_proofs.sh fails if a lemma is left incomplete (e.g. timeout) or a
  # result differs from expected_results.csv.
  "$formal_dir/run_proofs.sh" --out "$out_dir" --timeout "$FORMAL_TIMEOUT"
}

run_with_log() {
  local step="$1"
  local log_file="$2"
  shift 2
  log "START $step"
  local rc
  # Run each step in a strict subshell and still mirror output to console+log.
  # Using process substitution (not a pipeline) preserves the real exit code.
  set +e
  (
    set -euo pipefail
    "$@"
  ) > >(tee "$log_file") 2>&1
  rc=$?
  set -e
  if [[ "$rc" -ne 0 ]]; then
    log "FAILED $step (rc=$rc) - log: $log_file"
    return "$rc"
  fi
  log "DONE $step"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root) ROOT_DIR="${2:-}"; shift 2 ;;
    --results-dir) RESULTS_DIR="${2:-}"; shift 2 ;;
    --profile) PROFILE="${2:-}"; shift 2 ;;
    --tag) TAG="${2:-}"; shift 2 ;;
    --status-only) STATUS_ONLY=1; shift ;;
    --tcpreplay-image) TCPREPLAY_IMAGE="${2:-}"; shift 2 ;;
    --asyncua-image) ASYNCUA_IMAGE="${2:-}"; shift 2 ;;
    --wireshark-image) WIRESHARK_IMAGE="${2:-}"; shift 2 ;;
    --set-lab-images) DO_SET_LAB_IMAGES=1; shift ;;

    --skip-preflight) DO_PREFLIGHT=0; shift ;;
    --skip-clean) DO_CLEAN=0; shift ;;
    --skip-pull) DO_PULL=0; shift ;;
    --build-motra) DO_BUILD_MOTRA=1; shift ;;
    --build-otsec) DO_BUILD_OTSEC=1; shift ;;
    --skip-build-motra) DO_BUILD_MOTRA=0; shift ;;
    --skip-build-otsec) DO_BUILD_OTSEC=0; shift ;;
    --skip-maynard) DO_MAYNARD=0; shift ;;
    --skip-motra) DO_MOTRA=0; shift ;;
    --skip-otsec) DO_OTSEC=0; shift ;;
    --skip-cert-size) DO_CERT=0; shift ;;
    --skip-formal) DO_FORMAL=0; shift ;;
    --formal-timeout) FORMAL_TIMEOUT="${2:-}"; shift 2 ;;
    --variants) VARIANTS_SPEC="${2:-}"; shift 2 ;;
    --strict-quality) DO_STRICT_QUALITY=1; shift ;;
    --host-idle-max-busy) HOST_IDLE_MAX_BUSY="${2:-}"; shift 2 ;;

    --maynard-runs) MAYNARD_RUNS="${2:-}"; shift 2 ;;
    --maynard-timeout) MAYNARD_TIMEOUT="${2:-}"; shift 2 ;;
    --maynard-start-timeout) MAYNARD_START_TIMEOUT="${2:-}"; shift 2 ;;
    --maynard-duration) MAYNARD_DURATION="${2:-}"; shift 2 ;;
    --maynard-replay-window) MAYNARD_REPLAY_WINDOW="${2:-}"; shift 2 ;;
    --motra-runs) MOTRA_RUNS="${2:-}"; shift 2 ;;
    --motra-duration) MOTRA_DURATION="${2:-}"; shift 2 ;;
    --otsec-runs) OTSEC_RUNS="${2:-}"; shift 2 ;;
    --otsec-duration) OTSEC_DURATION="${2:-}"; shift 2 ;;
    --cert-runs) CERT_RUNS="${2:-}"; shift 2 ;;
    --cert-sessions) CERT_SESSIONS="${2:-}"; shift 2 ;;
    --cert-timeout) CERT_TIMEOUT="${2:-}"; shift 2 ;;
    --cert-key-bits) CERT_KEY_BITS="${2:-}"; shift 2 ;;
    --cert-mtu) CERT_MTUS="${2:-}"; shift 2 ;;
    --cert-keygen-timeout) CERT_KEYGEN_TIMEOUT="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "Unknown argument: $1" >&2
      usage
      exit 1
      ;;
  esac
done

if [[ -z "$RESULTS_DIR" ]]; then
  RESULTS_DIR="$ROOT_DIR/tests/TESTBEDS"
fi
if [[ -z "$TAG" ]]; then
  TAG="$PROFILE"
fi

set_profile_defaults

for n in \
  "$MAYNARD_RUNS" "$MAYNARD_TIMEOUT" "$MAYNARD_START_TIMEOUT" \
  "$MAYNARD_DURATION" "$MAYNARD_REPLAY_WINDOW" "$MOTRA_RUNS" "$MOTRA_DURATION" "$OTSEC_RUNS" "$OTSEC_DURATION" \
  "$CERT_RUNS" "$CERT_SESSIONS" "$CERT_TIMEOUT" "$CERT_KEYGEN_TIMEOUT" "$FORMAL_TIMEOUT"; do
  if ! is_number "$n"; then
    echo "Invalid numeric value: $n" >&2
    exit 1
  fi
done
if [[ -n "$HOST_IDLE_MAX_BUSY" && ! "$HOST_IDLE_MAX_BUSY" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
  echo "Invalid --host-idle-max-busy: '$HOST_IDLE_MAX_BUSY' (percent)" >&2
  exit 1
fi
# The runners read it from the environment (lib_host_load.sh).
export HOST_IDLE_MAX_BUSY
for csv_name in CERT_KEY_BITS CERT_MTUS; do
  if ! [[ "${!csv_name}" =~ ^[0-9]+(,[0-9]+)*$ ]]; then
    echo "Invalid ${csv_name}: '${!csv_name}' (comma separated numbers)" >&2
    exit 1
  fi
done
# shellcheck source=lib_pkiota_tables.sh
source "$ROOT_DIR/testbeds/lib_pkiota_tables.sh"
pkiota_expand_variants "$VARIANTS_SPEC" >/dev/null || exit 1

require_dir "$ROOT_DIR/testbeds"
require_file "$ROOT_DIR/testbeds/Maynard/run_maynard_overhead.sh"
require_file "$ROOT_DIR/testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4/run_motra_overhead.sh"
require_file "$ROOT_DIR/testbeds/ot-security-testbed/kathara-otsec-p4/run_otsec_overhead.sh"
require_file "$ROOT_DIR/testbeds/1client_1server/run_cert_size_overhead.sh"
require_file "$ROOT_DIR/testbeds/ot-security-testbed/certificates/create-certs.sh"
require_file "$ROOT_DIR/formal_verification/pk-iota/pk-iota.spthy"
require_file "$ROOT_DIR/formal_verification/pk-iota/run_proofs.sh"
require_file "$ROOT_DIR/formal_verification/pk-iota/gds.spthy"

log "root_dir=$ROOT_DIR"
log "results_dir=$RESULTS_DIR"
log "profile=$PROFILE tag=$TAG variants=$(pkiota_expand_variants "$VARIANTS_SPEC")"
log "host_idle_max_busy=${HOST_IDLE_MAX_BUSY:-off}"
log "tcpreplay_image=$TCPREPLAY_IMAGE"
log "asyncua_image=$ASYNCUA_IMAGE"
log "wireshark_image=$WIRESHARK_IMAGE"

if [[ "$STATUS_ONLY" -eq 1 ]]; then
  print_status
  exit 0
fi

mkdir -p "$RESULTS_DIR"
LOG_DIR="$RESULTS_DIR/logs/$(date +%Y%m%d_%H%M%S)_${TAG}"
mkdir -p "$LOG_DIR"
log "logs=$LOG_DIR"

# Setup steps abort everything on failure (nothing meaningful can follow),
# campaign steps do not: a broken testbed must not cost the others' results.
if [[ "$DO_PREFLIGHT" -eq 1 ]]; then
  run_with_log "preflight" "$LOG_DIR/01_preflight.log" run_preflight
fi
if [[ "$DO_CLEAN" -eq 1 ]]; then
  run_with_log "clean" "$LOG_DIR/02_clean.log" run_clean
fi
if [[ "$DO_SET_LAB_IMAGES" -eq 1 ]]; then
  run_with_log "set_lab_images" "$LOG_DIR/03_set_lab_images.log" run_set_lab_images
fi
if [[ "$DO_PULL" -eq 1 ]]; then
  run_with_log "pull_common_images" "$LOG_DIR/04_pull.log" run_pull_common_images
fi
if [[ "$DO_BUILD_MOTRA" -eq 1 ]]; then
  run_with_log "build_motra" "$LOG_DIR/05_build_motra.log" run_build_motra
fi
if [[ "$DO_BUILD_OTSEC" -eq 1 ]]; then
  run_with_log "build_otsec" "$LOG_DIR/06_build_otsec.log" run_build_otsec
fi
run_with_log "check_required_images" "$LOG_DIR/06b_check_images.log" run_check_required_images

FAILED_CAMPAIGNS=()
run_campaign_step() {
  local step="$1"
  local log_file="$2"
  shift 2
  if ! run_with_log "$step" "$log_file" "$@"; then
    FAILED_CAMPAIGNS+=("$step")
  fi
}

if [[ "$DO_MAYNARD" -eq 1 ]]; then
  run_campaign_step "maynard" "$LOG_DIR/07_maynard.log" run_maynard_campaign
fi
if [[ "$DO_MOTRA" -eq 1 ]]; then
  run_campaign_step "motra" "$LOG_DIR/08_motra.log" run_motra_campaign
fi
if [[ "$DO_OTSEC" -eq 1 ]]; then
  run_campaign_step "otsec" "$LOG_DIR/09_otsec.log" run_otsec_campaign
fi
if [[ "$DO_CERT" -eq 1 ]]; then
  run_campaign_step "cert_size" "$LOG_DIR/10_cert_size.log" run_cert_campaign
fi
if [[ "$DO_FORMAL" -eq 1 ]]; then
  run_campaign_step "formal" "$LOG_DIR/11_formal.log" run_formal_checks
fi

if [[ "${#FAILED_CAMPAIGNS[@]}" -gt 0 ]]; then
  log "COMPLETED WITH FAILURES: ${FAILED_CAMPAIGNS[*]}"
  log "Logs: $LOG_DIR"
  exit 1
fi
log "All requested steps completed."
log "Tip: run status check with:"
echo "  $SCRIPT_DIR/run.sh --root \"$ROOT_DIR\" --results-dir \"$RESULTS_DIR\" --status-only"

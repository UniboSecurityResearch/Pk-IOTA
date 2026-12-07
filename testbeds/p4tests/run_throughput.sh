#!/usr/bin/env bash
# T1: throughput and session churn of the Pk-IOTA data planes on bmv2.
# simple_switch (log off) runs in a kathara/p4 container (2 CPUs for the
# switch, plus the captures); tcpreplay runs in loriringhio97/tcpreplay in
# the same network namespace and sends the workloads of p4tput.py at fixed
# packet rates. Results: <out>/throughput.csv and <out>/<variant>__<workload>__<pps>/.
#
# Usage: run_throughput.sh [--out DIR] [--variants LIST] [--rates LIST]
#                          [--connections N] [--msg-pairs K]
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$REPO/tests/TESTBEDS/throughput_$(date +%Y%m%d_%H%M)"
P4_IMAGE="${P4_IMAGE:-kathara/p4@sha256:62d4511908530028e275420b644d05e45ed9b4f5d786b56a63b5fb287dcce6ef}"
REPLAY_IMAGE="${REPLAY_IMAGE:-loriringhio97/tcpreplay:v1}"
VARIANTS="ip_forward,opcua_forward,extraction,extraction_v2,sender_check_v2"
RATES="100,250,500,1000,2000,4000,8000,16000"
CONNECTIONS=1000
MSG_PAIRS=10
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    --variants) VARIANTS="$2"; shift 2 ;;
    --rates) RATES="$2"; shift 2 ;;
    --connections) CONNECTIONS="$2"; shift 2 ;;
    --msg-pairs) MSG_PAIRS="$2"; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
# Container names start with pkiotatput_: the host-load monitor counts them as
# the measured system (not as other load) and records their CPU and memory.
C=pkiotatput_sw
export KATHARA_DEVICE_PREFIX=pkiotatput
export HOST_IDLE_MAX_BUSY="${HOST_IDLE_MAX_BUSY:-3}" HOST_LOAD_STEP_SEC=10
log() { echo "[$(date -u +%FT%TZ)] $*" | tee -a "$OUT/run.log"; }
cleanup() { docker rm -f "$C" >/dev/null 2>&1 || true; }
trap cleanup EXIT

# shellcheck source=../lib_host_load.sh
source "$REPO/testbeds/lib_host_load.sh"

docker rm -f "$C" >/dev/null 2>&1 || true
docker run -d --name "$C" --cpus 4 --memory 6g --cap-add NET_ADMIN --cap-add NET_RAW \
  --sysctl net.ipv6.conf.all.disable_ipv6=1 -e PYTHONDONTWRITEBYTECODE=1 \
  -v "$REPO":/repo:ro -v "$OUT":/out --entrypoint sleep "$P4_IMAGE" infinity > /dev/null
py() { docker exec "$C" python3 /repo/testbeds/p4tests/p4tput.py "$@"; }
{
  echo "date=$(date -Is)"
  echo "git=$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null)$(git -C "$REPO" diff --quiet 2>/dev/null || echo +dirty)"
  echo "p4_image=$P4_IMAGE $(docker image inspect --format '{{.Id}}' "$P4_IMAGE" 2>/dev/null)"
  echo "replay_image=$REPLAY_IMAGE $(docker image inspect --format '{{.Id}}' "$REPLAY_IMAGE" 2>/dev/null)"
  echo "variants=$VARIANTS rates=$RATES connections=$CONNECTIONS msg_pairs=$MSG_PAIRS"
} > "$OUT/metadata.txt"

log "workloads: $CONNECTIONS connections, $MSG_PAIRS MSG pairs (steady)"
py prepare --connections "$CONNECTIONS" --msg-pairs "$MSG_PAIRS" >> "$OUT/run.log"
for wl in churn steady; do
  # clients (10.1.0.0/16) on t0, the server on t1
  docker run --rm -v "$OUT":/out "$REPLAY_IMAGE" tcpprep --cidr=10.1.0.0/16 -i "/out/$wl.pcap" -o "/out/$wl.cache"
done

for v in ${VARIANTS//,/ }; do
  log "variant $v"
  py start "$v"
  for wl in churn steady; do
    for r in ${RATES//,/ }; do
      tag="${v}__${wl}__${r}"
      host_wait_idle
      py reset
      py capture-start "$tag"
      host_load_monitor_start "$OUT/$tag/host_load.txt"
      docker run --rm --name pkiotatput_replay --network "container:$C" --cap-add NET_RAW --cap-add NET_ADMIN \
        --cpus 1 -v "$OUT":/out "$REPLAY_IMAGE" \
        tcpreplay -i t0 -I t1 -c "/out/$wl.cache" --pps="$r" "/out/$wl.pcap" > "$OUT/$tag.tcpreplay.txt" 2>&1 || true
      host_load_monitor_stop
      # an idle unit: the next one waits for one idle minute, not five
      if host_load_ok "$OUT/$tag/host_load.txt" >> "$OUT/run.log"; then HOST_LOAD_LAST_OK=1; else HOST_LOAD_LAST_OK=0; fi
      py capture-stop
      python3 - "$OUT/$tag.tcpreplay.txt" "$OUT/$tag/tcpreplay.json" <<'PY'
import json, re, sys
t = open(sys.argv[1]).read()
m = re.search(r"Rated:\s*[\d.]+\s*Bps,\s*[\d.]+\s*Mbps,\s*([\d.]+)\s*pps", t)
n = re.search(r"Actual:\s*(\d+)\s*packets", t)
json.dump({"pps": float(m.group(1)) if m else None, "packets": int(n.group(1)) if n else None}, open(sys.argv[2], "w"))
PY
      log "$tag: $(grep -h 'Rated:' "$OUT/$tag.tcpreplay.txt" | head -1)"
    done
  done
  py stop
done
py analyze | tee -a "$OUT/run.log"
log "done"

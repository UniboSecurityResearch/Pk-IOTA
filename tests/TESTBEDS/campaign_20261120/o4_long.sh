#!/usr/bin/env bash
# Pk-IOTA, JISA revision, step O4: long overhead runs of Maynard and OT-Security,
# so that the paper reports only long runs, as for MOTRA (O3 of final.sh).
#
#   Maynard  3 real-time replays of the whole traces (2 h 28 min: the dataset
#            is not longer), five data planes
#   OTSEC    3 runs x 4 h, five data planes
#
# Same code as the rest of campaign_20261120 (P4 unchanged since the
# slot-accounting fix of 2026-11-23). Timing runs only on an idle host (gate 3 %).
set -u
ROOT=/root/lorenzino/Pk-IOTA
T=$ROOT/tests/TESTBEDS
O=$T/campaign_20261120
LOCK=$ROOT/.kathara.lock
ALL=ip_forward,opcua_forward,extraction,extraction_v2,sender_check_v2
cd "$ROOT" || exit 1
log() { echo "[$(date -u +%FT%TZ)] $*" | tee -a "$O/queue.log"; }

log "O4 start (long runs: Maynard whole trace x3, OTSEC 4 h x3), git $(git rev-parse --short HEAD 2>/dev/null) + working tree"
flock "$LOCK" ./testbeds/run.sh --profile main --tag main_20261120 --variants "$ALL" --strict-quality \
  --skip-motra --skip-cert-size --skip-formal --skip-pull --maynard-runs 3 \
  --host-idle-max-busy 3 > "$O/O4.log" 2>&1
log "O4 end rc=$?"
log "all done"

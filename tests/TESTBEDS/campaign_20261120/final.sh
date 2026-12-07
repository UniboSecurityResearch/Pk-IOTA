#!/usr/bin/env bash
# Pk-IOTA: test campaign of the JISA revision, free networks only.
#
# History (see queue.log):
#  - 2026-11-20..23, first execution: unit tests, image builds, P1, M1, E2E, S1,
#    I1, N1, T1, O1, O2 and O3 up to run 2 / opcua_forward. O2 failed on OTSEC:
#    the per-source flow quota of the stateful data planes never released the
#    slots of connections refused by their peer, and locked out the OpenPLC.
#  - 2026-11-23: slot accounting fixed in testbeds/p4src/pkiota_v2_core.p4 (6 new
#    P1 cases); O3 stopped; every result of RCE (extraction_v2) and MCE
#    (sender_check_v2) deleted (list: .cache/invalid_paths.txt).
#  - This script: re-measures RCE and MCE in the same directories and completes
#    O3. Kept from the first execution, because their code did not change: FWD,
#    PAF, SRC (ip_forward, opcua_forward, extraction) in every step, the image
#    builds, forge and Move tests, and N1 (public testnets: propagation from the
#    ledger to the switch tables, which the fix does not touch).
#
#   U    python unit tests, controller go test -race
#   P1   packet suite (4 checking variants, 65 cases)
#   M1   MOTRA with the controller, 4 switches (anvil): MCE with 100 issue+revoke, RCE
#   E2E  file / anvil / iota-localnet x {RCE, MCE}; L1: 300 issue+revoke
#   S1   trust-set scalability, file ledger: 10..10000 certificates
#   I1   interoperability: asyncua, open62541, UA-.NET (OPC PLC), all variants
#   T1   throughput and session churn: RCE, MCE
#   O1   cert-size, MTU 1500 and 9000: RCE, MCE
#   O2   Maynard, OTSEC, MOTRA (short profile): RCE, MCE
#   O3   MOTRA long: run 1 RCE MCE; run 2 SRC RCE MCE; run 3 all five
# The timing campaigns (T1, O1-O3) run only on an idle host (gate 3 %).
# F1 (Tamarin) is not repeated: the model did not change since 2026-10-29.
set -u
ROOT=/root/lorenzino/Pk-IOTA
T=$ROOT/tests/TESTBEDS
O=$T/campaign_20261120
LOCK=$ROOT/.kathara.lock
NEW=extraction_v2,sender_check_v2
cd "$ROOT" || exit 1
log() { echo "[$(date -u +%FT%TZ)] $*" | tee -a "$O/queue.log"; }

log "campaign resumed after the slot-accounting fix, git $(git rev-parse --short HEAD 2>/dev/null) + working tree"

# ---------------------------------------------------------------- unit ----
PYTHONDONTWRITEBYTECODE=1 nice -n 5 python3 -m unittest discover -s tests > "$O/unit_python.log" 2>&1
log "U python rc=$? ($(tail -1 "$O/unit_python.log"))"
rm -rf .cache/ctlu && cp -a controller .cache/ctlu
docker run --rm --cpus 2 --memory 4g -e GOFLAGS=-mod=mod -e GOMODCACHE=/gomod -e GOCACHE=/gobuild \
  -v "$ROOT/.cache/go-mod:/gomod" -v "$ROOT/.cache/go-build:/gobuild" -v "$ROOT/.cache/ctlu:/src" -w /src \
  golang:1.25-bookworm sh -c 'gofmt -l . && go vet ./... && go test -race -count=1 ./...' > "$O/unit_go.log" 2>&1
log "U go rc=$?"
rm -rf .cache/ctlu

# ---------------------------------------------------------- functional ----
log "P1 start"
nice -n 5 testbeds/p4tests/run_p4_security_tests.sh --out "$O/p4_security" \
  --image kathara/p4@sha256:62d4511908530028e275420b644d05e45ed9b4f5d786b56a63b5fb287dcce6ef \
  > "$O/p4_security.console.log" 2>&1
log "P1 rc=$? ($(tail -1 "$O/p4_security.console.log"))"

M1=testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4/run_motra_controller.sh
for v in sender_check_v2 extraction_v2; do
  p=0
  [ "$v" = sender_check_v2 ] && p=100
  flock "$LOCK" "$M1" --variant "$v" --ledger evm --prop "$p" --out "$O/m1/evm_$v" > "$O/m1/evm_$v.console.log" 2>&1
  log "M1 $v rc=$? ($(tail -1 "$O/m1/evm_$v.console.log"))"
done

log "E2E start"
flock "$LOCK" testbeds/pkiota_e2e/run_matrix.sh --out "$O/e2e" --ledgers "file evm move" \
  --variants "extraction_v2 sender_check_v2" \
  --prop 300 --prop-variant "extraction_v2 sender_check_v2" > "$O/e2e.console.log" 2>&1
log "E2E rc=$? ($(grep -h 'as expected' "$O/e2e/summary.txt" 2>/dev/null | head -1))"

mkdir -p "$O/scale"
for v in extraction_v2 sender_check_v2; do
  flock "$LOCK" testbeds/pkiota_e2e/run_pkiota_e2e.sh --ledger file --variant "$v" --scenarios E2 \
    --scale 10,100,1000,10000 --out "$O/scale/file_$v" > "$O/scale/file_$v.console.log" 2>&1
  log "S1 $v rc=$? ($(tail -1 "$O/scale/file_$v/scale.csv" 2>/dev/null))"
done

flock "$LOCK" testbeds/interop/run_interop.sh --out "$O/interop" > "$O/interop.console.log" 2>&1
log "I1 rc=$? ($(tail -1 "$O/interop/run.log"))"

# -------------------------------------------------------------- timing ----
flock "$LOCK" testbeds/p4tests/run_throughput.sh --out "$O/throughput" --variants "$NEW" \
  >> "$O/throughput.console.log" 2>&1
log "T1 rc=$?"

log "O1 start (MTU 1500 and 9000)"
flock "$LOCK" ./testbeds/run.sh --profile short --tag 20261120 --variants "$NEW" --strict-quality \
  --cert-mtu 1500,9000 --skip-maynard --skip-motra --skip-otsec --skip-formal --skip-pull \
  --host-idle-max-busy 3 > "$O/O1b.log" 2>&1
log "O1 end rc=$?"

log "O2 start"
flock "$LOCK" ./testbeds/run.sh --profile short --tag 20261120 --variants "$NEW" --strict-quality \
  --skip-cert-size --skip-formal --skip-pull --host-idle-max-busy 3 > "$O/O2b.log" 2>&1
log "O2 end rc=$?"

log "O3 start (MOTRA long: missing units)"
MD=$ROOT/testbeds/motra/simple-water-treatment-plant/kathara-single-dev-p4
MOUT=$T/motra_overhead_main_20261120
o3() {  # FIRST RUNS VARIANTS
  ( cd "$MD" && HOST_IDLE_MAX_BUSY=3 flock "$LOCK" ./run_motra_overhead.sh --first-run "$1" --runs "$2" \
      --variant "$3" --duration-sec 14400 --warmup-sec 30 --out-dir "$MOUT" )
}
o3 1 1 "$NEW" > "$O/O3b.log" 2>&1
log "O3 run 1 rc=$?"
o3 2 2 "extraction,$NEW" >> "$O/O3b.log" 2>&1
log "O3 run 2 rc=$?"
o3 3 3 "ip_forward,opcua_forward,extraction,$NEW" >> "$O/O3b.log" 2>&1
log "O3 run 3 rc=$?"
( cd "$MD" && python3 ./analyze_motra_overhead.py --input-dir "$MOUT" --output-dir "$MOUT" \
    --require-extraction-opn-cert --skip-start-sec 1 --fail-on-quality ) >> "$O/O3b.log" 2>&1
log "O3 analysis rc=$?"

date -u +%FT%TZ > "$O/DONE"
log "all done"

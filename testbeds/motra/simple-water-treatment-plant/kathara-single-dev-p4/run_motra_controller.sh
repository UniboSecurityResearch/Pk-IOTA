#!/usr/bin/env bash
# M1: MOTRA with the Pk-IOTA controller (one controller, four switches).
# A copy of this lab (the overhead lab itself is not changed) gets a
# management network M (100.0.1.0/24) with the controller (ctl, GUI on the
# host port 3333) and a local ledger; the four switches run
# simple_switch_grpc (P4Runtime with mutual TLS on M) and receive their
# pipeline, their forwarding entries and the Pk-IOTA tables from the
# controller only. The MOTRA client and server certificates are issued and
# revoked on the ledger; each scenario restarts the OPC UA clients (each opens
# new secure channels) and counts, per switch, the
# certificate-bearing OpenSecureChannel requests entering it and leaving it,
# and the OpenSecureChannel responses leaving it: a request and a response
# crossing a switch = a secure channel through it.
#   M1s  the controller configures the four switches
#   M1a  empty ledger: no channel through any switch
#   M1b  client and server certificates issued: channels through every switch
#   M1c  s_ot restarted: the controller reinstalls it, channels everywhere
#   M1d  server certificate revoked: removed from every switch, no channel
# (a revoked certificate cannot be issued again, E7r of pkiota_e2e, and the
# MOTRA images share one client and one server certificate)
# --prop N adds N issue+revoke of throwaway certificates; propagation.csv has
# the time from the ledger submission to the entry written on each switch.
#
# Usage: run_motra_controller.sh [--variant V] [--ledger evm|file] [--out DIR]
#                                [--prop N] [--window SEC] [--keep]
#   --variant  sender_check_v2 (default) | extraction_v2 | sender_check |
#              extraction | ip_forward
set -euo pipefail

SRC_LAB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SRC_LAB/../../../.." && pwd)"
# shellcheck source=../../../lib_pkiota_tables.sh
source "$REPO/testbeds/lib_pkiota_tables.sh"
TOOL="$SRC_LAB/motra_controller_tool.py"
VARIANT=sender_check_v2
LEDGER=evm
OUT=""
PROP_N=0
WINDOW=45
KEEP=0
LEDGER_IMAGE="${LEDGER_IMAGE:-loriringhio97/pkiota-ledger:v1}"
# anvil account 0: public test key, never use it on a real network
ANVIL_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
ANVIL_ADDR=0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266

usage() { sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; }
while [[ $# -gt 0 ]]; do
  case "$1" in
    --variant) VARIANT="$2"; shift 2 ;;
    --ledger) LEDGER="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --prop) PROP_N="$2"; shift 2 ;;
    --window) WINDOW="$2"; shift 2 ;;
    --keep) KEEP=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option $1" >&2; usage >&2; exit 2 ;;
  esac
done
case "$VARIANT" in sender_check_v2|extraction_v2|sender_check|extraction|ip_forward) ;; *) echo "bad --variant $VARIANT" >&2; exit 2 ;; esac
case "$LEDGER" in evm|file) ;; *) echo "bad --ledger $LEDGER" >&2; exit 2 ;; esac
OUT="${OUT:-$REPO/tests/TESTBEDS/motra_controller_$(date +%Y%m%d_%H%M%S)/${LEDGER}_${VARIANT}}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
LAB="$OUT/lab"
SH="$LAB/shared"
RESULTS="$OUT/results.jsonl"
: > "$RESULTS"

SWITCHES=(s_it s_plc s_ot s_lsensor)
SWLIST="$(IFS=,; echo "${SWITCHES[*]}")"
declare -A PORTS=([s_it]=2 [s_plc]=3 [s_ot]=3 [s_lsensor]=2)
declare -A DEVID=([s_it]=1 [s_plc]=2 [s_ot]=3 [s_lsensor]=4)
OPCUA_CLIENTS=(headunit_dashboard plc_historian plc_logic water_tank_simulation)

log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$OUT/run.log" >&2; }
x() { kathara exec -d "$LAB" "$@"; }
# xb DEVICE 'shell code': output and exit code of the code, through files in
# shared/ (kathara exec exits 1 on an output chunk whose encoding chardet does
# not guess: testbeds/pkiota_e2e/run_pkiota_e2e.sh)
xb() {
  local d="$1" f="xb_${BASHPID}" rc
  shift
  x "$d" -- bash -lc "{ $*
} > /shared/$f.out 2> /shared/$f.err" >/dev/null 2>&1
  rc=$?
  cat "$SH/$f.out" 2>/dev/null
  cat "$SH/$f.err" >&2 2>/dev/null
  rm -f "$SH/$f.out" "$SH/$f.err"
  return $rc
}

cleanup() {
  set +e
  for sw in "${SWITCHES[@]}"; do x "$sw" -- pkill tcpdump >/dev/null 2>&1; done
  [[ $KEEP -eq 1 ]] || kathara lclean -d "$LAB" >/dev/null 2>&1
}
trap cleanup EXIT

wait_for() { # wait_for SECONDS DESCRIPTION COMMAND...
  local t="$1" what="$2" i
  shift 2
  for ((i = 0; i < t * 2; i++)); do
    if "$@" >/dev/null 2>&1; then return 0; fi
    sleep 0.5
  done
  log "timeout: $what"
  return 1
}

# ---------------------------------------------------------------- setup ----

prepare_lab() {
  rm -rf "$LAB"
  mkdir -p "$LAB" "$SH/pkiota/pipeline" "$SH/pkiota/state" "$SH/certs" "$SH/IOTA_src" "$LAB/ctl/etc/pkiota"
  (cd "$SRC_LAB" && tar -cf - lab.conf lab.dep ./*.startup "${SWITCHES[@]}") | (cd "$LAB" && tar -xf -)
  cp "$SRC_LAB/shared/common_service.sh" "$SH/"
  cp "$REPO/testbeds/pkiota_e2e/ledger.startup" "$LAB/"
  (cd "$REPO/IOTA_src" && tar --exclude=./admin/testnet/node_modules --exclude=./move/pkiota/build \
      -cf - admin) | (cd "$SH/IOTA_src" && tar -xf -)
  mkdir -p "$SH/IOTA_src/evm"
  (cd "$REPO/IOTA_src/evm" && tar --exclude=./out --exclude=./cache --exclude=./lib -cf - .) | (cd "$SH/IOTA_src/evm" && tar -xf -)
  rm -rf "$SH/IOTA_src/admin/state" "$SH/IOTA_src/admin/logs" "$SH/IOTA_src/admin/.env"
  printf 'LEDGER=%s\nEVM_BLOCK_TIME=%s\n' "$([[ $LEDGER == evm ]] && echo evm || echo none)" "${EVM_BLOCK_TIME:-1}" \
    > "$SH/pkiota/ledger.env"

  local sw id p ifaces mg
  for sw in "${SWITCHES[@]}"; do
    id="${DEVID[$sw]}"
    mg="${PORTS[$sw]}"
    case "$VARIANT" in
      extraction_v2|sender_check|sender_check_v2) pkiota_flatten "$VARIANT" "$LAB/$sw/active.p4" ;;
      extraction) cp "$LAB/$sw/opcua_extraction.p4" "$LAB/$sw/active.p4" ;;
      ip_forward) cp "$LAB/$sw/ip_forward.p4" "$LAB/$sw/active.p4" ;;
    esac
    # forwarding entries only: the Pk-IOTA tables come from the ledger
    grep -v -E -e "$PKIOTA_CERT_TABLES_RE" -e '^EOF[[:space:]]*$' "$SRC_LAB/$sw/commands.txt" > "$LAB/$sw/commands.txt"
    ifaces=""
    for ((p = 0; p < PORTS[$sw]; p++)); do ifaces+=" -i $((p + 1))@eth$p"; done
    cat > "$LAB/$sw/start_switch.sh" <<EOF
#!/bin/bash
# Start simple_switch_grpc without a program: the controller installs it over
# P4Runtime (mutual TLS). Also used to restart the switch in M1c.
until [ -s /shared/pkiota/pki/ca.pem ] && [ -s /shared/pkiota/pki/$sw.pem ]; do sleep 1; done
nohup simple_switch_grpc$ifaces --device-id $id --no-p4 --thrift-port 9090 -- \\
    --grpc-server-addr 100.0.1.$id:50051 --grpc-server-ssl \\
    --grpc-server-cacert /shared/pkiota/pki/ca.pem \\
    --grpc-server-cert /shared/pkiota/pki/$sw.pem --grpc-server-key /shared/pkiota/pki/$sw-key.pem \\
    --grpc-server-with-client-auth >> /shared/$sw.log 2>&1 &
EOF
    cat > "$LAB/$sw.startup" <<EOF
# M1 (run_motra_controller.sh): management port eth$mg, pipeline from the controller
ip addr add 100.0.1.$id/24 dev eth$mg
mkdir -p /shared/pkiota/pipeline
p4c-bm2-ss --p4runtime-files $sw.p4info.txtpb -o $sw.json active.p4 > /shared/$sw.p4c.log 2>&1 || exit 1
for f in $sw.json $sw.p4info.txtpb commands.txt:$sw.commands.txt; do
    src=\${f%%:*}; dst=\${f#*:}
    cp "\$src" "/shared/pkiota/pipeline/\$dst.tmp" && mv "/shared/pkiota/pipeline/\$dst.tmp" "/shared/pkiota/pipeline/\$dst"
done
bash /start_switch.sh
EOF
  done

  cat >> "$LAB/lab.conf" <<EOF

# --- M1 (run_motra_controller.sh): management network M, Pk-IOTA controller
# and local ledger; the last port of every switch is on M.
s_it[2]="M"
s_plc[3]="M"
s_ot[3]="M"
s_lsensor[2]="M"

ctl[0]="M"
ctl[bridged]=true
ctl[port]="3333:3333/tcp"
ctl[image]="loriringhio97/pkiota-controller:v1"
ctl[cpus]="1"
ctl[mem]="1g"

ledger[0]="M"
ledger[bridged]=true
ledger[image]="$LEDGER_IMAGE"
ledger[cpus]="2"
ledger[mem]="4g"
EOF
  cat > "$LAB/ctl.startup" <<'EOF'
ip addr add 100.0.1.10/24 dev eth0
# PKI of the management network (P4ICS scheme): one CA, the four switches and
# the controller.
if [ ! -s /shared/pkiota/pki/ca.pem ]; then
    rm -rf /shared/pkiota/pki.tmp
    pkiota-pki /shared/pkiota/pki.tmp s_it=100.0.1.1 s_plc=100.0.1.2 s_ot=100.0.1.3 s_lsensor=100.0.1.4 ctl=100.0.1.10
    mv /shared/pkiota/pki.tmp /shared/pkiota/pki
fi
[ -s /shared/pkiota/gui-password ] || head -c 12 /dev/urandom | base64 | tr -d '/+=' > /shared/pkiota/gui-password
until [ -s /shared/pkiota/ctl.yml ]; do sleep 1; done
pkiota-controller -config /shared/pkiota/ctl.yml > /shared/ctl.log 2>&1 &
EOF
  cat > "$LAB/ctl/etc/pkiota/topology.json" <<'EOF'
{
  "hosts": {"headunit_dashboard": {}, "plc_server": {}, "plc_historian": {}, "plc_logic": {},
            "levelsensor_server": {}, "valve_server": {}, "water_tank_simulation": {}},
  "switches": ["s_it", "s_plc", "s_ot", "s_lsensor"],
  "links": [["headunit_dashboard", "s_it-p1"], ["plc_server", "s_it-p2"],
            ["plc_server", "s_plc-p1"], ["plc_historian", "s_plc-p2"], ["plc_logic", "s_plc-p3"],
            ["plc_logic", "s_ot-p1"], ["levelsensor_server", "s_ot-p2"], ["valve_server", "s_ot-p3"],
            ["levelsensor_server", "s_lsensor-p1"], ["water_tank_simulation", "s_lsensor-p2"]]
}
EOF
  {
    echo "variant=$VARIANT"; echo "ledger=$LEDGER"; echo "date=$(date -Is)"
    echo "git=$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null)$(git -C "$REPO" diff --quiet 2>/dev/null || echo +dirty)"
    for i in kathara/p4 loriringhio97/pkiota-controller:v1 "$LEDGER_IMAGE" plc-server:kathara-net; do
      echo "image $i $(docker image inspect --format '{{.Id}}' "$i" 2>/dev/null)"
    done
  } > "$OUT/metadata.txt"
}

admin_env() {
  echo "EVM_RPC_URL=http://127.0.0.1:8545 EVM_ADMIN_KEY=$ANVIL_KEY EVM_CONFIRMATIONS=1"
  echo "PKIOTA_STATE_DIR=/shared/pkiota/state PKIOTA_ACTIONS_LOG=/shared/pkiota/admin_actions.jsonl"
}

configure_controller() {
  local ledger_yaml sw
  case "$LEDGER" in
    evm)
      wait_for 60 anvil xb ledger 'cast block-number --rpc-url http://127.0.0.1:8545'
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=deploy ./evm_deploy.sh" >> "$OUT/run.log" 2>&1
      # shellcheck disable=SC1091
      source "$SH/pkiota/state/evm.env"
      ledger_yaml="  evm:
    rpc: http://100.0.1.20:8545
    contract: $EVM_REGISTRY
    start_block: $EVM_DEPLOY_BLOCK
    admin: $ANVIL_ADDR"
      ;;
    file)
      : > "$SH/pkiota/ledger.jsonl"
      ledger_yaml="  file:
    path: /shared/pkiota/ledger.jsonl"
      ;;
  esac
  for sw in "${SWITCHES[@]}"; do
    wait_for 180 "$sw pipeline compiled" test -s "$SH/pkiota/pipeline/$sw.commands.txt" || return 1
  done
  {
    cat <<EOF
name: ctl
gui:
  listen: 0.0.0.0:3333
  user: admin
  password_file: /shared/pkiota/gui-password
  topology: /etc/pkiota/topology.json
tls:
  ca: /shared/pkiota/pki/ca.pem
  cert: /shared/pkiota/pki/ctl.pem
  key: /shared/pkiota/pki/ctl-key.pem
ledger:
  backend: $LEDGER
  poll: 500ms
$ledger_yaml
policy: {allow_none: true, allow_sign: false}
resync: 10s
events_log: /shared/pkiota/ctl_events.jsonl
switches:
EOF
    for sw in "${SWITCHES[@]}"; do
      cat <<EOF
  - name: $sw
    address: 100.0.1.${DEVID[$sw]}:50051
    device_id: ${DEVID[$sw]}
    pipeline: push
    json: /shared/pkiota/pipeline/$sw.json
    p4info: /shared/pkiota/pipeline/$sw.p4info.txtpb
    commands: /shared/pkiota/pipeline/$sw.commands.txt
EOF
    done
  } > "$SH/pkiota/ctl.yml.tmp"
  mv "$SH/pkiota/ctl.yml.tmp" "$SH/pkiota/ctl.yml"
}

api() { xb ctl "curl -s -u admin:\$(cat /shared/pkiota/gui-password) 'http://127.0.0.1:3333$1'"; }

ready_count() {
  api /api/switches | python3 -c 'import json,sys
d = json.load(sys.stdin)
d = d.get("switches", d) if isinstance(d, dict) else d
print(sum(1 for s in d or [] if s.get("ready")))' 2>/dev/null || echo 0
}
all_ready() { [[ "$(ready_count)" == "${#SWITCHES[@]}" ]]; }
ready_switch() { api /api/switches | python3 "$TOOL" switch-ready "$1" "$2"; } # NAME T0: configured again

thumb_of() { python3 -c "import hashlib,sys; print(hashlib.sha1(open(sys.argv[1],'rb').read()).hexdigest())" "$SH/certs/$1.der"; }

motra_certs() { # the certificates baked into the MOTRA images
  local img
  img="$(awk -F'"' '$0 ~ "^plc_server\\[image\\]=" {print $2}' "$LAB/lab.conf")"
  docker run --rm --entrypoint cat "$img" /pki/client-cert.pem | openssl x509 -outform DER -out "$SH/certs/motra-client.der"
  docker run --rm --entrypoint cat "$img" /pki/server-cert.pem | openssl x509 -outform DER -out "$SH/certs/motra-server.der"
}

throwaway_cert() { # throwaway_cert NAME: self-signed RSA 2048 test certificate
  openssl req -x509 -newkey rsa:2048 -nodes -keyout /dev/null -subj "/CN=pkiota-m1-$1" -days 30 \
    -outform DER -out "$SH/certs/$1.der" 2>/dev/null
}

issue() { # issue NAME
  case "$LEDGER" in
    evm) xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=$1 ./evm_issue.sh /shared/certs/$1.der 4102444800" >> "$OUT/run.log" 2>&1 ;;
    file)
      python3 - "$SH/certs/$1.der" "$SH/pkiota/ledger.jsonl" "$SH/pkiota/admin_actions.jsonl" "$1" <<'PY'
import base64, hashlib, json, sys, time
der = open(sys.argv[1], 'rb').read()
t = time.time()
open(sys.argv[2], 'a').write(json.dumps({"op": "issue", "der": base64.b64encode(der).decode(), "not_after": 4102444800}) + "\n")
open(sys.argv[3], 'a').write(json.dumps({"backend": "file", "action": "issue", "label": sys.argv[4], "t_submit": t,
    "t_confirmed": time.time(), "ok": True, "id": "0x" + hashlib.sha256(der).hexdigest(),
    "thumbprint": "0x" + hashlib.sha1(der).hexdigest()}) + "\n")
PY
      ;;
  esac
}

revoke() { # revoke NAME
  case "$LEDGER" in
    evm) xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=$1 ./evm_revoke.sh /shared/certs/$1.der" >> "$OUT/run.log" 2>&1 ;;
    file)
      python3 - "$SH/certs/$1.der" "$SH/pkiota/ledger.jsonl" "$SH/pkiota/admin_actions.jsonl" "$1" <<'PY'
import hashlib, json, sys, time
der = open(sys.argv[1], 'rb').read()
t = time.time()
open(sys.argv[2], 'a').write(json.dumps({"op": "revoke", "id": hashlib.sha256(der).hexdigest()}) + "\n")
open(sys.argv[3], 'a').write(json.dumps({"backend": "file", "action": "revoke", "label": sys.argv[4], "t_submit": t,
    "t_confirmed": time.time(), "ok": True, "id": "0x" + hashlib.sha256(der).hexdigest(),
    "thumbprint": "0x" + hashlib.sha1(der).hexdigest()}) + "\n")
PY
      ;;
  esac
}

on_all() { # on_all THUMB insert|delete T0: entry written on every switch
  [[ "$VARIANT" == ip_forward ]] && { sleep 3; return 0; }  # no Pk-IOTA tables
  wait_for 120 "$1 $2 on every switch" python3 "$TOOL" wait-table "$SH/pkiota/ctl_events.jsonl" "$1" "$2" "$3" "$SWLIST"
}

restart_opcua_clients() { # each client opens new secure channels at start
  local dev
  for dev in "${OPCUA_CLIENTS[@]}"; do
    x "$dev" -- sh -lc "nohup /start_app.sh >> /shared/${dev}.log 2>&1 &" >/dev/null 2>&1 || true
  done
}

window() { # window NAME: restart the clients, capture WINDOW s on every switch, count
  local name="$1" sw p dir
  local -a jobs=()
  rm -f "$SH/${name}"_*.pcap
  # egress first: no packet enters a switch while its egress tcpdump is not running yet
  for dir in out in; do
    for sw in "${SWITCHES[@]}"; do
      for ((p = 0; p < PORTS[$sw]; p++)); do
        x "$sw" -- tcpdump -U -Q "$dir" -i "eth$p" -w "/shared/${name}_${sw}_eth${p}_${dir}.pcap" tcp port 4840 >/dev/null 2>&1 &
        jobs+=("$!")
      done
    done
    sleep 2
  done
  sleep 2
  restart_opcua_clients
  sleep "$WINDOW"
  for sw in "${SWITCHES[@]}"; do x "$sw" -- sh -lc "pkill -f 'tcpdump.*Q in' || true" >/dev/null 2>&1 || true; done
  sleep 2
  for sw in "${SWITCHES[@]}"; do x "$sw" -- pkill tcpdump >/dev/null 2>&1 || true; done
  for p in "${jobs[@]}"; do wait "$p" 2>/dev/null || true; done
  mkdir -p "$OUT/captures"
  mv "$SH/${name}"_*.pcap "$OUT/captures/" 2>/dev/null || true
  python3 "$TOOL" count "$OUT/captures" "$name" "$SWLIST" > "$OUT/${name}_counts.json"
}

# observed outcome of a window: ok (requests and responses crossed every
# switch), fail (nothing crossed any switch, every switch received requests),
# partial / no_attempts
observed() {
  python3 - "$OUT/$1_counts.json" <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
fwd = [v["requests_out"] + v["responses_out"] for v in c.values()]
req = [v["requests_in"] for v in c.values()]
if all(v["requests_out"] > 0 and v["responses_out"] > 0 for v in c.values()):
    print("ok")
elif all(r == 0 for r in fwd):
    print("fail" if all(q > 0 for q in req) else "no_attempts")
else:
    print("partial")
PY
}

expect() {
  case "$VARIANT:$1" in
    *:M1s) echo ok ;;
    ip_forward:*) echo ok ;;
    *:M1a|*:M1d) echo fail ;;
    *) echo ok ;;
  esac
}

record() { # record SCENARIO DESCRIPTION OBSERVED DETAIL_JSON
  local exp pass=false
  exp="$(expect "$1")"
  [[ "$exp" == "$3" ]] && pass=true
  printf '{"scenario":"%s","description":"%s","ledger":"%s","variant":"%s","expected":"%s","observed":"%s","pass":%s,"detail":%s}\n' \
    "$1" "$2" "$LEDGER" "$VARIANT" "$exp" "$3" "$pass" "${4:-null}" >> "$RESULTS"
  log "$1 $2: expected $exp, observed $3 -> $([[ $pass == true ]] && echo PASS || echo FAIL)"
}

scenario() { # scenario NAME DESCRIPTION: capture window + record
  window "$1"
  record "$1" "$2" "$(observed "$1")" "$(cat "$OUT/$1_counts.json")"
}

# ------------------------------------------------------------ scenarios ----

main() {
  log "M1 MOTRA + controller: ledger=$LEDGER variant=$VARIANT out=$OUT"
  prepare_lab
  kathara lclean -d "$LAB" >/dev/null 2>&1 || true
  kathara lstart -d "$LAB" --noterminals >> "$OUT/run.log" 2>&1
  configure_controller
  local t0 ok=fail
  t0="$(date +%s.%N)"
  wait_for 180 "controller configured the four switches" all_ready && ok=ok
  record M1s "controller installs pipeline and entries on the four switches" "$ok" \
    "{\"ready\":$(ready_count),\"seconds\":$(python3 -c "import time; print(round(time.time()-$t0,3))")}"
  set +e
  motra_certs
  local client server
  client="$(thumb_of motra-client)"
  server="$(thumb_of motra-server)"

  scenario M1a "empty ledger: no secure channel through any switch"

  t0="$(date +%s.%N)"
  issue motra-server
  issue motra-client
  on_all "$client" insert "$t0"
  on_all "$server" insert "$t0"
  scenario M1b "client and server certificates issued: channels through every switch"

  t0="$(date +%s.%N)"
  xb s_ot 'pkill -x simple_switch_g; sleep 1; bash /start_switch.sh' >/dev/null
  wait_for 120 "s_ot configured again" ready_switch s_ot "$t0"
  log "s_ot configured again after $(python3 -c "import time; print(round(time.time()-$t0,3))") s"
  scenario M1c "s_ot restarted: reinstalled by the controller, channels through every switch"

  t0="$(date +%s.%N)"
  revoke motra-server
  on_all "$server" delete "$t0"
  scenario M1d "server certificate revoked: no secure channel through any switch"

  if [[ "$PROP_N" -gt 0 ]]; then
    log "propagation: $PROP_N issue+revoke on four switches"
    local i th
    for ((i = 1; i <= PROP_N; i++)); do
      throwaway_cert "p$i"
      th="$(thumb_of "p$i")"
      t0="$(date +%s.%N)"
      issue "p$i" || { log "issue p$i failed"; continue; }
      on_all "$th" insert "$t0"
      t0="$(date +%s.%N)"
      revoke "p$i" || { log "revoke p$i failed"; continue; }
      on_all "$th" delete "$t0"
    done
  fi

  cp "$SH"/pkiota/ctl_events.jsonl "$SH"/pkiota/admin_actions.jsonl "$OUT/" 2>/dev/null || true
  cp "$SH"/*.log "$OUT/" 2>/dev/null || true
  api /api/state > "$OUT/final_state.json" || true
  api /api/switches > "$OUT/switches.json" || true
  python3 "$TOOL" propagation "$OUT" "$SWLIST" > /dev/null || true
  local total passed
  total="$(grep -c . "$RESULTS")"
  passed="$(grep -c '"pass":true' "$RESULTS" || true)"
  log "done: $passed/$total scenarios as expected; results in $RESULTS"
  [[ "$passed" -eq "$total" ]]
}

main "$@"

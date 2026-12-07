#!/usr/bin/env bash
# End-to-end tests of Pk-IOTA in Kathara: ledger -> controller -> P4 switch
# -> OPC UA. Every scenario is an OPC UA session (or an attack) whose outcome
# is compared with the one expected for the P4 variant; see README.md.
#
# Usage: run_pkiota_e2e.sh [--ledger L] [--variant V] [--out DIR]
#                          [--scenarios LIST] [--prop N] [--keep]
#   --ledger     evm (anvil) | move (iota-localnet) | file | evm-testnet |
#                move-testnet (free public testnets: throwaway keys funded by
#                the faucets, see IOTA_src/README.md)
#   --variant    extraction_v2 (default) | sender_check | sender_check_v2 |
#                extraction | ip_forward
#   --scenarios  comma separated (default: all): E1..E12,W1,A1,D1,D2,R1,R2,G1
#   --prop N     also measure N issue+revoke propagations (default 0)
#   --scale LIST trust-set scalability (file ledger): grow the trusted set to
#                each size of LIST (e.g. 10,100,1000,10000) with ECDSA P-256
#                certificates and measure, at each size, the installation
#                time, sessions, issue/revoke propagation and a controller
#                restart (scale.csv)
#   --keep       leave the lab running at the end
set -euo pipefail

SRC_LAB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SRC_LAB/../.." && pwd)"
# host load and resource use of the devices (containers.txt), every 10 s
# shellcheck source=../lib_host_load.sh
source "$REPO/testbeds/lib_host_load.sh"
HOST_LOAD_STEP_SEC=10
LEDGER=evm
VARIANT=extraction_v2
OUT=""
SCENARIOS=all
PROP_N=0
SCALE=""
KEEP=0
LEDGER_IMAGE="${LEDGER_IMAGE:-loriringhio97/pkiota-ledger:v1}"
# anvil accounts 0 and 1: public test keys, never use them on a real network
ANVIL_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
ANVIL_ADDR=0xf39fd6e51aad88f6f4ce6ab8827279cfffb92266
ANVIL_KEY1=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d
SERVER=10.0.0.2
ROGUE=10.0.0.3

usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; }
while [[ $# -gt 0 ]]; do
  case "$1" in
    --ledger) LEDGER="$2"; shift 2 ;;
    --variant) VARIANT="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --scenarios) SCENARIOS="$2"; shift 2 ;;
    --prop) PROP_N="$2"; shift 2 ;;
    --scale) SCALE="$2"; shift 2 ;;
    --keep) KEEP=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option $1" >&2; usage >&2; exit 2 ;;
  esac
done
case "$LEDGER" in evm|move|file|evm-testnet|move-testnet) ;; *) echo "bad --ledger $LEDGER" >&2; exit 2 ;; esac
BACKEND="${LEDGER%-testnet}"
NETWORK=local
[[ "$LEDGER" == *-testnet ]] && NETWORK=testnet
EVM_TESTNET_RPC="${EVM_TESTNET_RPC:-https://json-rpc.evm.testnet.iota.cafe}"
MOVE_TESTNET_RPC="${MOVE_TESTNET_RPC:-https://api.testnet.iota.cafe}"
TESTNET_EVM_KEY=""
# Pre-funded L1 testnet key (iota client config + keystore), kept outside
# the repository and the results: fund its address at
# https://faucet.testnet.iota.cafe (captcha) before testnet runs.
TESTNET_SECRETS="${TESTNET_SECRETS:-$REPO/.secrets}"
case "$VARIANT" in extraction_v2|sender_check|sender_check_v2|extraction|ip_forward) ;; *) echo "bad --variant $VARIANT" >&2; exit 2 ;; esac
OUT="${OUT:-$REPO/tests/TESTBEDS/pkiota_e2e_$(date +%Y%m%d_%H%M%S)/${LEDGER}_${VARIANT}}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
LAB="$OUT/lab"
SH="$LAB/shared"
RESULTS="$OUT/results.jsonl"
: > "$RESULTS"

log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$OUT/run.log" >&2; }
x() { kathara exec -d "$LAB" "$@"; }                  # x DEVICE -- CMD...
# xb DEVICE 'shell code': output and exit code of the code. The output goes
# through files in shared/: kathara exec decodes every output chunk with the
# encoding chardet guesses and exits 1 when it guesses none (e.g. a chunk with
# "~{" or ESC), which lost the result of a command that worked.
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
want() { [[ "$SCENARIOS" == all || ",$SCENARIOS," == *",$1,"* ]]; }

cleanup() {
  host_load_monitor_stop
  if [[ $KEEP -eq 0 ]]; then
    kathara lclean -d "$LAB" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

# ---------------------------------------------------------------- setup ----

prepare_lab() {
  rm -rf "$LAB"
  mkdir -p "$LAB"
  (cd "$SRC_LAB" && tar --exclude='./shared/pkiota' --exclude='./shared/certs' --exclude='./shared/*.log' \
      -cf - lab.conf ./*.startup s1 ctl shared) | (cd "$LAB" && tar -xf -)
  mkdir -p "$SH/pkiota/pipeline" "$SH/pkiota/state" "$SH/certs" "$SH/IOTA_src"
  # sources only: no npm modules or Move build output (about 120 MB per run)
  (cd "$REPO/IOTA_src" && tar --exclude=./admin/testnet/node_modules --exclude=./move/pkiota/build \
      -cf - admin move) | (cd "$SH/IOTA_src" && tar -xf -)
  mkdir -p "$SH/IOTA_src/evm"
  (cd "$REPO/IOTA_src/evm" && tar --exclude=./out --exclude=./cache --exclude=./lib -cf - .) | (cd "$SH/IOTA_src/evm" && tar -xf -)
  rm -rf "$SH/IOTA_src/admin/state" "$SH/IOTA_src/admin/logs" "$SH/IOTA_src/admin/.env"
  case "$VARIANT" in
    extraction_v2|sender_check|sender_check_v2) "$REPO/testbeds/p4src/flatten.sh" "$VARIANT" "$LAB/s1/active.p4" ;;
    extraction) cp "$REPO/testbeds/1client_1server/s1/opcua_extraction.p4" "$LAB/s1/active.p4" ;;
    ip_forward) cp "$REPO/testbeds/1client_1server/s1/ip_forward.p4" "$LAB/s1/active.p4" ;;
  esac
  # strict anti-spoofing on the programs that have src_guard: each port
  # accepts only the address of its host (formal model and D2)
  case "$VARIANT" in
    extraction_v2|sender_check|sender_check_v2)
      cat >> "$LAB/s1/commands.txt" <<'CMDS'
table_add src_guard guard_pass 1 0x00000000000000000000ffff0a000001/128 =>
table_add src_guard guard_pass 2 0x00000000000000000000ffff0a000002/128 =>
table_add src_guard guard_pass 3 0x00000000000000000000ffff0a000003/128 =>
table_set_default src_guard guard_drop
CMDS
      ;;
  esac
  local image="$LEDGER_IMAGE"
  sed -i "s#^ledger\[image\]=.*#ledger[image]=\"$image\"#" "$LAB/lab.conf"
  # on a testnet the ledger device only runs the administrator tools
  printf 'LEDGER=%s\nEVM_BLOCK_TIME=%s\n' "$([[ $NETWORK == local ]] && echo "$BACKEND" || echo none)" \
    "${EVM_BLOCK_TIME:-1}" > "$SH/pkiota/ledger.env"
  {
    echo "variant=$VARIANT"; echo "ledger=$LEDGER"; echo "date=$(date -Is)"
    echo "git=$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null)$(git -C "$REPO" diff --quiet 2>/dev/null || echo +dirty)"
    for i in kathara/p4 loriringhio97/asyncua:v1 loriringhio97/pkiota-controller:v1 "$image"; do
      echo "image $i $(docker image inspect --format '{{.Id}}' "$i" 2>/dev/null)"
    done
  } > "$OUT/metadata.txt"
}

# put_secret FILE DEST: copy a file into the ledger container without
# passing through the shared directory (which ends up in the results).
put_secret() {
  local c
  c="$(docker ps --filter label=app=kathara --filter label=name=ledger --format '{{.Names}}' | head -1)"
  [[ -n "$c" ]] || { log "no ledger container"; return 1; }
  docker exec "$c" mkdir -p "$(dirname "$2")"
  docker cp "$1" "$c:$2" >/dev/null
}

# host_dns DEVICE...: give the devices the DNS servers of the host. The lab
# images ship an empty /etc/resolv.conf and Kathara does not fill it, so a
# bridged device reaches the Internet but resolves no name (testnet RPCs).
host_dns() {
  local d c r=/run/systemd/resolve/resolv.conf
  [[ -f "$r" ]] || r=/etc/resolv.conf
  for d in "$@"; do
    c="$(docker ps --filter label=app=kathara --filter label=name="$d" --format '{{.Names}}' | head -1)"
    [[ -n "$c" ]] || { log "no $d container"; return 1; }
    grep -E '^(nameserver|search|options)' "$r" | grep -v -E '^nameserver (127\.|::1)' \
      | docker exec -i "$c" sh -c 'cat > /etc/resolv.conf'
  done
}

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

admin_env() { # environment of the admin scripts inside the ledger device
  case "$LEDGER" in
    evm) echo "EVM_RPC_URL=http://127.0.0.1:8545 EVM_ADMIN_KEY=${1:-$ANVIL_KEY} EVM_CONFIRMATIONS=1" ;;
    evm-testnet) echo "EVM_RPC_URL=$EVM_TESTNET_RPC EVM_ADMIN_KEY=${1:-$TESTNET_EVM_KEY} EVM_CONFIRMATIONS=1 EVM_LEGACY=1" ;;
    move) echo "MOVE_CLIENT_CONFIG=/root/iota-client.yaml MOVE_RPC_URL=http://127.0.0.1:9000" ;;
    move-testnet) echo "MOVE_CLIENT_CONFIG=/root/iota-client.yaml MOVE_RPC_URL=$MOVE_TESTNET_RPC" ;;
  esac
  echo "PKIOTA_STATE_DIR=/shared/pkiota/state PKIOTA_ACTIONS_LOG=/shared/pkiota/admin_actions.jsonl"
}

deploy_ledger() {
  case "$LEDGER" in
    evm)
      wait_for 60 anvil xb ledger 'cast block-number --rpc-url http://127.0.0.1:8545'
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=deploy ./evm_deploy.sh" >> "$OUT/run.log" 2>&1
      # shellcheck disable=SC1091
      source "$SH/pkiota/state/evm.env"
      LEDGER_YAML="  evm:
    rpc: http://100.0.1.20:8545
    contract: $EVM_REGISTRY
    start_block: $EVM_DEPLOY_BLOCK
    admin: $ANVIL_ADDR"
      ;;
    move)
      wait_for 240 "iota faucet" xb ledger 'curl -s -o /dev/null http://127.0.0.1:9123/'
      xb ledger 'C=/root/iota-client.yaml; iota client --client.config $C -y envs >/dev/null 2>&1
        iota client --client.config $C new-env --alias local --rpc http://127.0.0.1:9000 \
          --grpc http://127.0.0.1:50051 --faucet http://127.0.0.1:9123/v1/gas >/dev/null
        iota client --client.config $C switch --env local >/dev/null
        iota client --client.config $C faucet >/dev/null
        for i in $(seq 1 30); do iota client --client.config $C gas --json | grep -q gasCoinId && break; sleep 2; done' >> "$OUT/run.log" 2>&1
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=deploy ./move_publish.sh" >> "$OUT/run.log" 2>&1
      # shellcheck disable=SC1091
      source "$SH/pkiota/state/move.env"
      MOVE_ADMIN="$(xb ledger 'iota client --client.config /root/iota-client.yaml active-address' | tr -d '\r\n ')"
      LEDGER_YAML="  move:
    rpc: http://100.0.1.20:9000
    package: $MOVE_PACKAGE_ID
    registry: $MOVE_REGISTRY_ID
    admin: $MOVE_ADMIN
    admin_cap: $MOVE_ADMINCAP_ID"
      ;;
    file)
      : > "$SH/pkiota/ledger.jsonl"
      LEDGER_YAML="  file:
    path: /shared/pkiota/ledger.jsonl"
      ;;
    evm-testnet)
      # testnet-only administrator key, kept in $TESTNET_SECRETS so that a
      # rerun reuses its L2 balance; funded from the L1 testnet key through
      # the L1 -> L2 deposit (IOTA_src/admin/testnet/fund_evm.mjs)
      local w addr bal wallet="$TESTNET_SECRETS/evm-testnet-admin.json"
      if [[ ! -s "$wallet" ]]; then
        w="$(xb ledger 'cast wallet new --json')"
        (umask 077 && printf '%s\n' "$w" > "$wallet")
      fi
      addr="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[0]["address"])' "$wallet")"
      TESTNET_EVM_KEY="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[0]["private_key"])' "$wallet")"
      bal="$(xb ledger "cast balance $addr --rpc-url $EVM_TESTNET_RPC" | tr -d '\r\n ')"
      # N1 (2026-10-28, gas price 10 gwei): issue ~715k gas, revoke ~29k, so
      # ~0.0075 IOTA (18 decimals on L2) per issue+revoke; keep 20% margin
      # plus 0.1 IOTA for the deploy and the scenario transactions
      if [[ "$bal" =~ ^[0-9]+$ ]] && python3 -c 'import sys; sys.exit(int(sys.argv[1]) < (int(sys.argv[2]) + 5) * 9 * 10**15 + 10**17)' "$bal" "$PROP_N"; then
        log "evm-testnet administrator $addr: reusing its L2 balance ($bal wei)"
      else
        log "evm-testnet administrator $addr: L1 -> L2 deposit from the pre-funded testnet key"
        mkdir -p "$REPO/.cache/npm"
        docker run --rm --cpus 1 --memory 1g -v "$REPO/IOTA_src/admin/testnet:/w" -v "$REPO/.cache/npm:/root/.npm" \
          -v "$TESTNET_SECRETS:/s:ro" -w /w node:22-bookworm \
          sh -c "npm install --no-audit --no-fund --loglevel=error >/dev/null && node fund_evm.mjs $addr ${TESTNET_FUND_IOTA:-3} /s/iota.keystore" \
          >> "$OUT/run.log" 2>&1 || log "funding failed"
      fi
      wait_for 180 "testnet funds" xb ledger "[ \"\$(cast balance $addr --rpc-url $EVM_TESTNET_RPC)\" != 0 ]"
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=deploy ./evm_deploy.sh" >> "$OUT/run.log" 2>&1
      # shellcheck disable=SC1091
      source "$SH/pkiota/state/evm.env"
      LEDGER_YAML="  evm:
    rpc: $EVM_TESTNET_RPC
    contract: $EVM_REGISTRY
    start_block: $EVM_DEPLOY_BLOCK
    max_range: 500
    admin: $addr"
      echo "admin=$addr registry=$EVM_REGISTRY deploy_block=$EVM_DEPLOY_BLOCK rpc=$EVM_TESTNET_RPC" >> "$OUT/metadata.txt"
      ;;
    move-testnet)
      # the pre-funded testnet key is the administrator
      put_secret "$TESTNET_SECRETS/iota-testnet-client.yaml" /root/iota-client.yaml
      put_secret "$TESTNET_SECRETS/iota.keystore" /s/iota.keystore
      xb ledger 'iota client --client.config /root/iota-client.yaml switch --env testnet >/dev/null
        iota client --client.config /root/iota-client.yaml gas --json | grep -q gasCoinId' >> "$OUT/run.log" 2>&1 \
        || log "no gas coin for the testnet administrator: fund it at https://faucet.testnet.iota.cafe"
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=deploy ./move_publish.sh" >> "$OUT/run.log" 2>&1
      # shellcheck disable=SC1091
      source "$SH/pkiota/state/move.env"
      MOVE_ADMIN="$(xb ledger 'iota client --client.config /root/iota-client.yaml active-address' | tr -d '\r\n ')"
      LEDGER_YAML="  move:
    rpc: $MOVE_TESTNET_RPC
    package: $MOVE_PACKAGE_ID
    registry: $MOVE_REGISTRY_ID
    admin: $MOVE_ADMIN
    admin_cap: $MOVE_ADMINCAP_ID"
      echo "admin=$MOVE_ADMIN package=$MOVE_PACKAGE_ID registry=$MOVE_REGISTRY_ID rpc=$MOVE_TESTNET_RPC" >> "$OUT/metadata.txt"
      ;;
  esac
  cat > "$SH/pkiota/ctl.yml.tmp" <<EOF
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
  backend: $BACKEND
  poll: $([[ $NETWORK == local ]] && echo 500ms || echo 1s)
$LEDGER_YAML
policy: {allow_none: true, allow_sign: false}
resync: 10s
events_log: /shared/pkiota/ctl_events.jsonl
switches:
  - name: s1
    address: 100.0.1.1:50051
    device_id: 1
    pipeline: push
    json: /shared/pkiota/pipeline/s1.json
    p4info: /shared/pkiota/pipeline/s1.p4info.txtpb
    commands: /shared/pkiota/pipeline/s1.commands.txt
EOF
  mv "$SH/pkiota/ctl.yml.tmp" "$SH/pkiota/ctl.yml"
}

api() { # api PATH: JSON from the controller (inside the ctl device)
  xb ctl "curl -s -u admin:\$(cat /shared/pkiota/gui-password) 'http://127.0.0.1:3333$1'"
}

switch_ready() { api /api/switches | grep -q '"ready": true'; }

# installed THUMBPRINT / removed THUMBPRINT: the controller has (not) the
# thumbprint in thumbprint_table of s1.
cert_field() { # cert_field THUMBPRINT FIELD
  api /api/certs | python3 -c "import json,sys
for c in json.load(sys.stdin) or []:
    if c.get('thumbprint') == sys.argv[1]:
        v = c.get(sys.argv[2]) or {}
        print('yes' if v.get('s1') else 'no'); break
else: print('no')" "$1" "$2"
}
cert_status() { # cert_status THUMBPRINT: the controller's status of the certificate
  api /api/certs | python3 -c "import json,sys
for c in json.load(sys.stdin) or []:
    if c.get('thumbprint') == sys.argv[1]:
        print(c.get('status', '')); break" "$1"
}
installed() { [[ "$(cert_field "$1" installed)" == yes && "$(cert_field "$1" removed)" == no ]]; }
removed() { [[ "$(cert_field "$1" removed)" == yes ]]; }

thumb_of() { python3 -c "import hashlib,sys; print(hashlib.sha1(open(sys.argv[1],'rb').read()).hexdigest())" "$SH/certs/$1.der"; }

gencert() { # gencert DEVICE NAME [BITS]
  xb "$1" "python3 /shared/pkiota_ua.py gencert --name $2 --out /shared/certs --bits ${3:-2048}" >> "$OUT/run.log"
}

issue() { # issue NAME [NOT_AFTER_UNIX] [ADMIN_KEY]: returns the script status
  local na="${2:-4102444800}"
  case "$BACKEND" in
    evm|move)
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env "${3:-}" | tr '\n' ' ') PKIOTA_LABEL=$1 ./${BACKEND}_issue.sh /shared/certs/$1.der $na" >> "$OUT/run.log" 2>&1 ;;
    file)
      python3 - "$SH/certs/$1.der" "$na" "$SH/pkiota/ledger.jsonl" "$SH/pkiota/admin_actions.jsonl" "$1" <<'PY'
import base64, hashlib, json, sys, time
der = open(sys.argv[1], 'rb').read()
t = time.time()
open(sys.argv[3], 'a').write(json.dumps({"op": "issue", "der": base64.b64encode(der).decode(), "not_after": int(sys.argv[2])}) + "\n")
open(sys.argv[4], 'a').write(json.dumps({"backend": "file", "action": "issue", "label": sys.argv[5], "t_submit": t,
    "t_confirmed": time.time(), "ok": True, "id": "0x" + hashlib.sha256(der).hexdigest(),
    "thumbprint": "0x" + hashlib.sha1(der).hexdigest()}) + "\n")
PY
      ;;
  esac
}

revoke() { # revoke NAME
  case "$BACKEND" in
    evm|move)
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=$1 ./${BACKEND}_revoke.sh /shared/certs/$1.der" >> "$OUT/run.log" 2>&1 ;;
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

ua_client() { # ua_client DEVICE URL CERT [extra args]: prints the JSON line
  local dev="$1" url="$2" cert="$3"
  shift 3
  xb "$dev" "timeout 60 python3 /shared/pkiota_ua.py client --url $url --cert /shared/certs/$cert.der --key /shared/certs/$cert-key.pem $*" 2>/dev/null | grep '^{' | tail -1 || true
}

start_server() { # start_server DEVICE CERT PORT
  xb "$1" "nohup python3 /shared/pkiota_ua.py server --cert /shared/certs/$2.der --key /shared/certs/$2-key.pem --port $3 > /shared/server_$1_$3.log 2>&1 & disown"
  wait_for 30 "server $1:$3" grep -q SERVER_READY "$SH/server_$1_$3.log"
}

stop_server() { xb "$1" "pkill -f 'pkiota_ua.py (server|mitm).*--port $2' || true" >/dev/null; }

set_mss() { # set_mss DEVICE MSS|off
  if [[ "$2" == off ]]; then
    xb "$1" 'ip route change 10.0.0.0/24 dev eth0' >/dev/null
  else
    xb "$1" "ip route change 10.0.0.0/24 dev eth0 advmss $2" >/dev/null
  fi
}

# Expected outcome of a scenario for the variant: ok (session established /
# attack succeeds) or fail.
expect() {
  local s="$1"
  case "$VARIANT:$s" in
    sender_check:E2b) echo fail ;;  # certificate split over segments (limitation)
    *:E2|*:E2b|*:E7|*:R1legit|*:R1held|*:R2legit|*:A1|*:D1|*:D2) echo ok ;;
    *:E12) echo fail ;;
    sender_check:E11|sender_check_v2:E11) echo fail ;;  # rogue OPNs never reach the server
    *:E11) echo ok ;;               # receiver check only: they do (No_Rogue_Client)
    ip_forward:*) echo ok ;;
    extraction:E10a|extraction:E10b|extraction:E10c) echo ok ;;   # fail-open bypasses
    *) echo fail ;;
  esac
}

record() { # record SCENARIO DESCRIPTION OBSERVED(ok|fail) DETAIL_JSON
  local exp
  exp="$(expect "$1")"
  local pass=false
  [[ "$exp" == "$3" ]] && pass=true
  printf '{"scenario":"%s","description":"%s","ledger":"%s","variant":"%s","expected":"%s","observed":"%s","pass":%s,"detail":%s}\n' \
    "$1" "$2" "$LEDGER" "$VARIANT" "$exp" "$3" "$pass" "${4:-null}" >> "$RESULTS"
  log "$1 $2: expected $exp, observed $3 -> $([[ $pass == true ]] && echo PASS || echo FAIL)"
}

outcome() { [[ "$1" == *'"ok": true'* ]] && echo ok || echo fail; }

session() { # session SCENARIO DESCRIPTION DEVICE URL CERT [extra]
  local s="$1" d="$2" r
  shift 2
  r="$(ua_client "$@")"
  record "$s" "$d" "$(outcome "$r")" "${r:-null}"
}

count_opn_from() { # OPNs with a certificate from the adversary in a pcap of shared/
  python3 "$SH/count_opn.py" "$SH/$1" "$ROGUE" | python3 -c 'import json,sys; print(json.load(sys.stdin)["with_certificate"])'
}

# ------------------------------------------------------------ scenarios ----

# thumbprints installed on s1, as reported by the controller
switch_thumbs() {
  api /api/switches | python3 -c "import json,sys
s = json.load(sys.stdin) or []
print(s[0].get('thumbprints', 0) if s else 0)"
}

# scale_runs: trust-set scalability (file ledger only), see --scale.
scale_runs() {
  [[ "$BACKEND" == file ]] || { log "--scale needs --ledger file"; return 0; }
  local csv="$OUT/scale.csv" target have add t0 t1 base i r ok med
  echo "size,added,install_s,install_rate_per_s,sessions_ok,session_median_ms,restart_ready_s,ctl_mem_mb" > "$csv"
  if [[ ! -s "$SH/certs/client5.der" ]]; then
    gencert h1 client5
    issue client5
    wait_for 60 "client5 installed" bash -c "$(declare -f api cert_field installed x xb); SH='$SH' LAB='$LAB'; installed $(thumb_of client5)" || true
  fi
  base="$(switch_thumbs)"
  have=0
  for target in ${SCALE//,/ }; do
    add=$((target - have))
    (( add > 0 )) || continue
    log "scale: adding $add certificates (trusted set $target + $base)"
    t0="$(date +%s.%N)"
    xb h1 "python3 - $have $add /shared/pkiota/ledger.jsonl <<'PY'
import base64, datetime, json, sys
from cryptography import x509
from cryptography.x509.oid import NameOID
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
start, n, path = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
key = ec.generate_private_key(ec.SECP256R1())  # one key: only the certificates differ
now = datetime.datetime.now(datetime.timezone.utc)
end = now + datetime.timedelta(days=30)
lines = []
for i in range(start, start + n):
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, 'scale-%d' % i)])
    c = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
         .serial_number(x509.random_serial_number()).not_valid_before(now - datetime.timedelta(minutes=5))
         .not_valid_after(end).sign(key, hashes.SHA256()))
    der = c.public_bytes(serialization.Encoding.DER)
    lines.append(json.dumps({'op': 'issue', 'der': base64.b64encode(der).decode(), 'not_after': int(end.timestamp())}))
with open(path, 'a') as f:
    f.write('\\n'.join(lines) + '\\n')
PY" >> "$OUT/run.log" 2>&1
    have=$target
    # installed on the switch: the base certificates plus the new ones
    for ((i = 0; i < 3600; i++)); do
      [[ "$(switch_thumbs)" -ge $((base + have)) ]] && break
      sleep 0.5
    done
    t1="$(date +%s.%N)"
    # sessions with the real client certificate
    local times=()
    ok=0
    for ((i = 0; i < 10; i++)); do
      r="$(ua_client h1 "$SERVER_URL" client5)"
      if [[ "$(outcome "$r")" == ok ]]; then
        ok=$((ok + 1))
        times+=("$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(round(1000*(d["t_session"]-d["t_start"]),1))' "$r")")
      fi
    done
    med="$(printf '%s\n' "${times[@]:-}" | sort -n | awk '{a[NR]=$1} END {print (NR ? a[int((NR+1)/2)] : "")}')"
    # issue/revoke propagation at this size (labels s<size>_<i>)
    for ((i = 1; i <= 10; i++)); do
      gencert h1 "s${target}_$i" >/dev/null
      issue "s${target}_$i"
      wait_for 120 "s${target}_$i installed" bash -c "$(declare -f api cert_field installed x xb); SH='$SH' LAB='$LAB'; installed $(thumb_of "s${target}_$i")" || true
      revoke "s${target}_$i"
      wait_for 120 "s${target}_$i removed" bash -c "$(declare -f api cert_field removed x xb); SH='$SH' LAB='$LAB'; removed $(thumb_of "s${target}_$i")" || true
    done
    # controller restart: time until the switch is ready with every entry
    local tr0 tr1
    tr0="$(date +%s.%N)"
    xb ctl 'pkill -f "^pkiota-controller "; for i in $(seq 1 20); do pgrep -f "^pkiota-controller " >/dev/null || break; sleep 0.5; done
      nohup pkiota-controller -config /shared/pkiota/ctl.yml >> /shared/ctl.log 2>&1 & disown' >/dev/null || true
    for ((i = 0; i < 3600; i++)); do
      switch_ready 2>/dev/null && [[ "$(switch_thumbs)" -ge $((base + have)) ]] && break
      sleep 0.5
    done
    tr1="$(date +%s.%N)"
    local mem
    mem="$(awk '$2 ~ /_ctl_/ {sub("mem_bytes=", "", $4); m = $4} END {printf "%.1f", m / 1048576}' "$OUT/containers.txt" 2>/dev/null)"
    printf '%s,%s,%s,%s,%s,%s,%s,%s\n' "$target" "$add" \
      "$(python3 -c "print(round($t1 - $t0, 3))")" "$(python3 -c "print(round($add / max($t1 - $t0, 1e-9), 1))")" \
      "$ok" "$med" "$(python3 -c "print(round($tr1 - $tr0, 3))")" "$mem" >> "$csv"
    log "scale $target: $(tail -1 "$csv")"
  done
}

main() {
  log "Pk-IOTA e2e: ledger=$LEDGER variant=$VARIANT out=$OUT"
  prepare_lab
  kathara lclean -d "$LAB" >/dev/null 2>&1 || true
  kathara lstart -d "$LAB" --noterminals >> "$OUT/run.log" 2>&1
  host_load_monitor_start "$OUT/host_load.txt"
  if [[ "$NETWORK" == testnet ]]; then
    host_dns ledger ctl
    wait_for 60 "testnet RPC reachable from the lab" xb ledger \
      "curl -s -m 10 -o /dev/null $([[ $BACKEND == evm ]] && echo "$EVM_TESTNET_RPC" || echo "$MOVE_TESTNET_RPC")" \
      || { log "the lab cannot reach the testnet: aborting"; exit 1; }
  fi
  deploy_ledger
  wait_for 120 "controller configured the switch" switch_ready
  # From here on a failing step must not stop the other scenarios.
  set +e

  gencert h2 server
  gencert h1 client
  gencert h1 client2
  gencert h1 client3
  gencert m1 rogue
  SERVER_URL="opc.tcp://$SERVER:4840/"
  start_server h2 server 4840
  start_server m1 rogue 4840
  start_server m1 rogue 4841

  if want E1; then session E1 "legitimate session, empty ledger" h1 "$SERVER_URL" client; fi

  issue server
  issue client
  wait_for 60 "server+client installed" bash -c "$(declare -f api cert_field installed x xb); SH='$SH' LAB='$LAB'; installed $(thumb_of server) && installed $(thumb_of client)" || true
  if want E2; then session E2 "legitimate session, certificates issued" h1 "$SERVER_URL" client; fi
  if want E2b; then
    set_mss h1 536; set_mss h2 536
    session E2b "legitimate session, OPN split over TCP segments (MSS 536)" h1 "$SERVER_URL" client
    set_mss h1 off; set_mss h2 off
  fi
  if want E3; then session E3 "rogue server (own certificate)" h1 "opc.tcp://$ROGUE:4840/" client; fi
  if want E4; then
    xb h2 "nohup tcpdump -i eth0 -U -w /shared/e4_h2.pcap 'src host $ROGUE and tcp[((tcp[12:1] & 0xf0) >> 2):4] = 0x4f504e46' >/dev/null 2>&1 & disown"
    sleep 1
    session E4 "rogue client (own certificate)" m1 "$SERVER_URL" rogue
    sleep 1
    xb h2 'pkill tcpdump || true' >/dev/null
    local n
    n="$(count_opn_from e4_h2.pcap)"
    record E11 "rogue OPN (with certificate) delivered to the server" "$([[ "${n:-0}" -gt 0 ]] && echo ok || echo fail)" \
      "$(python3 "$SH/count_opn.py" "$SH/e4_h2.pcap" "$ROGUE")"
  fi
  if want E5; then
    xb m1 "nohup python3 /shared/pkiota_ua.py mitm --up-url $SERVER_URL --cert /shared/certs/rogue.der --key /shared/certs/rogue-key.pem --port 4842 --result /shared/mitm_up.json > /shared/mitm.log 2>&1 & disown"
    wait_for 40 mitm grep -q MITM_READY "$SH/mitm.log" || true
    local r up
    r="$(ua_client h1 "opc.tcp://$ROGUE:4842/" client)"
    up="$(cat "$SH/mitm_up.json" 2>/dev/null || echo null)"
    local o=fail
    [[ "$(outcome "$r")" == ok && "$up" == *'"ok": true'* ]] && o=ok
    record E5 "middleperson (rogue certificates on both sides)" "$o" "{\"victim\":${r:-null},\"upstream\":$up}"
    stop_server m1 4842
  fi
  if want E10a; then
    set_mss m1 536
    session E10a "rogue client advertising MSS 536" m1 "$SERVER_URL" rogue
    set_mss m1 off
  fi
  if want E10b; then session E10b "rogue server on port 4841" h1 "opc.tcp://$ROGUE:4841/" client; fi
  if want E10c; then
    set_mss m1 536
    session E10c "rogue server advertising MSS 536" h1 "opc.tcp://$ROGUE:4840/" client
    set_mss m1 off
  fi
  if want E12; then session E12 "SecurityPolicy None session" h1 "$SERVER_URL" client --policy none; fi

  if want E6; then
    # A session held across secure channel renewals (4 s lifetime) while
    # the client certificate is revoked.
    xb h1 "nohup python3 /shared/pkiota_ua.py client --url $SERVER_URL --cert /shared/certs/client.der --key /shared/certs/client-key.pem --hold 40 --lifetime-ms 4000 > /shared/e6_hold.json 2>/shared/e6_hold.err & disown"
    sleep 8
    local t_rev
    t_rev="$(date +%s.%N)"
    revoke client
    wait_for 60 "client removed" bash -c "$(declare -f api cert_field removed x xb); SH='$SH' LAB='$LAB'; removed $(thumb_of client)" || true
    session E6 "new session after revocation of the client certificate" h1 "$SERVER_URL" client
    wait_for 60 "held session ended" grep -q '^{' "$SH/e6_hold.json" || true
    local held
    held="$(grep '^{' "$SH/e6_hold.json" | tail -1)"
    record E6b "session held across renewals survives the revocation" "$(outcome "$held")" "{\"hold\":${held:-null},\"t_revoke_submit\":$t_rev}"
  fi
  if want E7; then
    issue client2
    wait_for 60 "client2 installed" bash -c "$(declare -f api cert_field installed x xb); SH='$SH' LAB='$LAB'; installed $(thumb_of client2)" || true
    session E7 "new client certificate after a revocation" h1 "$SERVER_URL" client2
    local rc=0
    issue client || rc=$?
    sleep 3
    # The ledger refuses it: the contract / Move package reverts, the file
    # backend has no ledger logic and the controller ignores it. Either way
    # the certificate must stay out of the switch.
    local refused=no gone=yes
    if [[ $rc -ne 0 ]] || grep -q 'revocation is final' "$SH/pkiota/ctl_events.jsonl" 2>/dev/null; then refused=yes; fi
    if [[ "$VARIANT" != ip_forward && "$(cert_field "$(thumb_of client)" removed)" != yes ]]; then gone=no; fi
    printf '{"scenario":"E7r","description":"re-issuing a revoked certificate is refused","ledger":"%s","variant":"%s","expected":"refused","observed":"%s","pass":%s,"detail":{"issue_rc":%s,"still_removed":"%s"}}\n' \
      "$LEDGER" "$VARIANT" "$([[ $refused == yes ]] && echo refused || echo accepted)" \
      "$([[ $refused == yes && $gone == yes ]] && echo true || echo false)" "$rc" "$gone" >> "$RESULTS"
  fi
  if want E8; then
    local na=$(( $(date +%s) + 30 ))
    issue client3 "$na"
    wait_for 60 "client3 installed" bash -c "$(declare -f api cert_field installed x xb); SH='$SH' LAB='$LAB'; installed $(thumb_of client3)" || true
    local before
    before="$(ua_client h1 "$SERVER_URL" client3)"
    sleep $(( na - $(date +%s) + 3 ))
    local after
    after="$(ua_client h1 "$SERVER_URL" client3)"
    local o=fail
    [[ "$(outcome "$after")" == ok ]] && o=ok
    record E8 "session after the ledger notAfter" "$o" "{\"before\":${before:-null},\"after\":${after:-null},\"not_after\":$na}"
  fi
  if want E9 && [[ "$NETWORK" == local && "$BACKEND" != file ]]; then
    local rc=0
    if [[ "$LEDGER" == evm ]]; then
      issue rogue 4102444800 "$ANVIL_KEY1" || rc=$?
    else
      xb ledger 'C=/root/iota-client.yaml; iota client --client.config $C new-address --key-scheme ed25519 --alias other >/dev/null 2>&1; iota client --client.config $C switch --address other >/dev/null; iota client --client.config $C faucet >/dev/null; sleep 5' >> "$OUT/run.log" 2>&1
      issue rogue || rc=$?
      xb ledger "C=/root/iota-client.yaml; iota client --client.config \$C switch --address $MOVE_ADMIN >/dev/null" >> "$OUT/run.log" 2>&1
    fi
    sleep 3
    session E9 "rogue client after a non-administrator issuance attempt (rc=$rc)" m1 "$SERVER_URL" rogue
  fi

  if want W1; then
    # a certificate the controller's policy refuses (RSA-1024): the ledger
    # accepts it, the controller lists it as rejected and never installs it
    gencert h1 weak 1024
    issue weak || true
    wait_for 30 "weak certificate processed" bash -c "$(declare -f api cert_status x xb); SH='$SH' LAB='$LAB'; [[ -n \"\$(cert_status $(thumb_of weak))\" ]]" || true
    local wst w
    wst="$(cert_status "$(thumb_of weak)")"
    w="$(ua_client h1 "$SERVER_URL" weak)"
    printf '{"scenario":"W1","description":"certificate with a 1024-bit RSA key refused by the controller policy","ledger":"%s","variant":"%s","expected":"rejected","observed":"%s","pass":%s,"detail":{"session":%s}}\n' \
      "$LEDGER" "$VARIANT" "${wst:-none}" "$([[ $wst == rejected ]] && echo true || echo false)" "${w:-null}" >> "$RESULTS"
    log "W1 weak certificate: status ${wst:-none}"
  fi
  if want A1 && [[ "$NETWORK" == local && "$BACKEND" != file ]]; then
    # rotation of the administrator: the old key loses the role, the new
    # one issues a certificate and the controller follows it without being
    # reconfigured
    gencert h1 client4
    local rc_t=0 rc_old=0 rc_new=0
    if [[ "$LEDGER" == evm ]]; then
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=rotate ./evm_transfer_admin.sh $ANVIL_KEY1" >> "$OUT/run.log" 2>&1 || rc_t=$?
      issue client4 4102444800 "$ANVIL_KEY" || rc_old=$?
      issue client4 4102444800 "$ANVIL_KEY1" || rc_new=$?
    else
      local other
      xb ledger 'C=/root/iota-client.yaml; iota client --client.config $C new-address --key-scheme ed25519 --alias other >/dev/null 2>&1
        iota client --client.config $C switch --address other >/dev/null; iota client --client.config $C faucet >/dev/null; sleep 5' >> "$OUT/run.log" 2>&1
      other="$(xb ledger 'iota client --client.config /root/iota-client.yaml active-address' | tr -d '\r\n ')"
      xb ledger "C=/root/iota-client.yaml; iota client --client.config \$C switch --address $MOVE_ADMIN >/dev/null" >> "$OUT/run.log" 2>&1
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=rotate ./move_transfer_admin.sh $other" >> "$OUT/run.log" 2>&1 || rc_t=$?
      issue client4 || rc_old=$?
      xb ledger "C=/root/iota-client.yaml; iota client --client.config \$C switch --address other >/dev/null" >> "$OUT/run.log" 2>&1
      issue client4 || rc_new=$?
      xb ledger "C=/root/iota-client.yaml; iota client --client.config \$C switch --address $MOVE_ADMIN >/dev/null" >> "$OUT/run.log" 2>&1
    fi
    wait_for 60 "client4 installed" bash -c "$(declare -f api cert_field installed x xb); SH='$SH' LAB='$LAB'; installed $(thumb_of client4)" || true
    session A1 "certificate issued by the new administrator after a rotation (rc transfer=$rc_t new=$rc_new)" h1 "$SERVER_URL" client4
    printf '{"scenario":"A1old","description":"issuance by the old administrator after the rotation is refused","ledger":"%s","variant":"%s","expected":"refused","observed":"%s","pass":%s,"detail":{"issue_rc":%s}}\n' \
      "$LEDGER" "$VARIANT" "$([[ $rc_old -ne 0 ]] && echo refused || echo accepted)" \
      "$([[ $rc_old -ne 0 ]] && echo true || echo false)" "$rc_old" >> "$RESULTS"
    # hand the role back (a second rotation, which the controller follows
    # too): the later scenarios and the propagation runs use the first key
    local rc_back=0
    if [[ "$LEDGER" == evm ]]; then
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env "$ANVIL_KEY1" | tr '\n' ' ') PKIOTA_LABEL=rotate_back ./evm_transfer_admin.sh $ANVIL_KEY" >> "$OUT/run.log" 2>&1 || rc_back=$?
    else
      xb ledger "C=/root/iota-client.yaml; iota client --client.config \$C switch --address other >/dev/null" >> "$OUT/run.log" 2>&1
      xb ledger "cd /shared/IOTA_src/admin && $(admin_env | tr '\n' ' ') PKIOTA_LABEL=rotate_back ./move_transfer_admin.sh $MOVE_ADMIN" >> "$OUT/run.log" 2>&1 || rc_back=$?
      xb ledger "C=/root/iota-client.yaml; iota client --client.config \$C switch --address $MOVE_ADMIN >/dev/null" >> "$OUT/run.log" 2>&1
    fi
    [[ $rc_back -eq 0 ]] || log "A1: handing the administrator role back failed (rc=$rc_back)"
  fi
  if want D1 || want D2; then
    gencert h1 client5
    issue client5
    wait_for 60 "client5 installed" bash -c "$(declare -f api cert_field installed x xb); SH='$SH' LAB='$LAB'; installed $(thumb_of client5)" || true
  fi
  if want D1; then
    # flow-table exhaustion: a 30 s SYN flood from the adversary's own
    # address (its RSTs suppressed, so that every SYN stays half-open)
    xb m1 "iptables -C OUTPUT -p tcp --tcp-flags RST RST -j DROP 2>/dev/null || iptables -A OUTPUT -p tcp --tcp-flags RST RST -j DROP" >/dev/null
    xb m1 "timeout 30 hping3 -q -S -s 1024 -p ++5000 --flood $SERVER 2>&1 | tail -2" > "$OUT/d1_hping.txt" || true
    sleep 1
    session D1 "legitimate session after a 30 s SYN flood from the adversary's address" h1 "$SERVER_URL" client5
  fi
  if want D2; then
    # the same with random (spoofed) source addresses
    xb m1 "timeout 30 hping3 -q -S --rand-source -p ++5000 --flood $SERVER 2>&1 | tail -2" > "$OUT/d2_hping.txt" || true
    sleep 1
    session D2 "legitimate session after a 30 s SYN flood with spoofed source addresses" h1 "$SERVER_URL" client5
  fi

  if want R1; then
    # a session open across the restart must survive: the controller does
    # not reload an unchanged program (it would reset the flow state)
    xb h1 "nohup python3 /shared/pkiota_ua.py client --url $SERVER_URL --cert /shared/certs/client2.der --key /shared/certs/client2-key.pem --hold 25 > /shared/r1_hold.json 2>/shared/r1_hold.err & disown"
    sleep 4
    # (the process name is truncated to 15 characters: match the command line)
    xb ctl 'pkill -f "^pkiota-controller "; for i in $(seq 1 20); do pgrep -f "^pkiota-controller " >/dev/null || break; sleep 0.5; done
      nohup pkiota-controller -config /shared/pkiota/ctl.yml >> /shared/ctl.log 2>&1 & disown' >/dev/null || true
    sleep 2
    wait_for 60 "controller back" switch_ready || true
    session R1legit "legitimate session after a controller restart" h1 "$SERVER_URL" client2
    session R1rogue "rogue client after a controller restart" m1 "$SERVER_URL" rogue
    wait_for 60 "held session ended" grep -q '^{' "$SH/r1_hold.json" || true
    local held1
    held1="$(grep '^{' "$SH/r1_hold.json" | tail -1)"
    record R1held "session open across a controller restart" "$(outcome "$held1")" "${held1:-null}"
  fi
  if want R2; then
    local t0
    t0="$(date +%s.%N)"
    xb s1 'pkill -x simple_switch_g; sleep 1; bash /start_switch.sh' >/dev/null
    local ok=0 i r
    for ((i = 0; i < 60; i++)); do
      r="$(ua_client h1 "$SERVER_URL" client2 --timeout 5)"
      if [[ "$(outcome "$r")" == ok ]]; then ok=1; break; fi
    done
    record R2legit "legitimate session after a switch restart" "$([[ $ok -eq 1 ]] && echo ok || echo fail)" \
      "{\"seconds_to_recover\":$(python3 -c "import time; print(round(time.time()-$t0,3))"),\"last\":${r:-null}}"
    session R2rogue "rogue client after a switch restart" m1 "$SERVER_URL" rogue
  fi
  if want G1; then
    local pw code_noauth code page
    pw="$(cat "$SH/pkiota/gui-password")"
    code_noauth="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3333/api/state || true)"
    code="$(curl -s -o "$OUT/gui_index.html" -w '%{http_code}' -u "admin:$pw" http://127.0.0.1:3333/ || true)"
    curl -s -u "admin:$pw" http://127.0.0.1:3333/pkiota -o "$OUT/gui_pkiota.html" || true
    curl -s -u "admin:$pw" http://127.0.0.1:3333/api/state -o "$OUT/gui_state.json" || true
    page=fail
    [[ "$code_noauth" == 401 && "$code" == 200 ]] && grep -q 'Switch s1' "$OUT/gui_index.html" && page=ok
    printf '{"scenario":"G1","description":"GUI published on the host port 3333 with authentication","ledger":"%s","variant":"%s","expected":"ok","observed":"%s","pass":%s,"detail":{"no_auth":"%s","auth":"%s"}}\n' \
      "$LEDGER" "$VARIANT" "$page" "$([[ $page == ok ]] && echo true || echo false)" "$code_noauth" "$code" >> "$RESULTS"
  fi

  if [[ "$PROP_N" -gt 0 ]]; then
    log "propagation: $PROP_N issue+revoke"
    local i th
    # A random pause (0-1 s) before every transaction. Without it the loop
    # keeps the same phase with respect to the block timer (anvil
    # --block-time 1) and to the controller poll (500 ms, both divide 1 s),
    # and the mean depends on that phase: in L1 of 2026-10-31 t_submit mod 1 s
    # had a std of 0.08-0.10 s (0.29 if uniform).
    jitter() { sleep "0.$(printf '%03d' $((RANDOM % 1000)))"; }
    for ((i = 1; i <= PROP_N; i++)); do
      gencert h1 "p$i" >/dev/null
      th="$(thumb_of "p$i")"
      jitter
      issue "p$i" || { log "issue p$i failed"; continue; }
      wait_for 120 "p$i installed" bash -c "$(declare -f api cert_field installed x xb); SH='$SH' LAB='$LAB'; installed $th" || true
      jitter
      revoke "p$i" || { log "revoke p$i failed"; continue; }
      wait_for 120 "p$i removed" bash -c "$(declare -f api cert_field removed x xb); SH='$SH' LAB='$LAB'; removed $th" || true
    done
  fi

  if [[ -n "$SCALE" ]]; then
    scale_runs
  fi

  host_load_monitor_stop
  # raw outputs
  cp "$SH"/pkiota/ctl_events.jsonl "$SH"/pkiota/admin_actions.jsonl "$OUT/" 2>/dev/null || true
  cp "$SH"/*.log "$SH"/*.json "$OUT/" 2>/dev/null || true
  api /api/state > "$OUT/final_state.json" || true
  api '/getCounters?switch=s1' > "$OUT/counters.json" || true
  local total passed
  total="$(grep -c . "$RESULTS")"
  passed="$(grep -c '"pass":true' "$RESULTS" || true)"
  log "done: $passed/$total scenarios as expected; results in $RESULTS"
  [[ "$passed" -eq "$total" ]]
}

main "$@"

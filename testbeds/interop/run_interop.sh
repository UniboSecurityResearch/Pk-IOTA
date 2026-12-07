#!/usr/bin/env bash
# Interoperability of the Pk-IOTA data planes with three OPC UA stacks:
# asyncua (Python), open62541 (C) and UA-.NET Standard (OPC PLC). One Kathara
# lab per data plane: the clients (asyncua, open62541) on switch port 1, the
# servers (asyncua, open62541, OPC PLC) on port 2. The tables are programmed
# with simple_switch_CLI from the trusted certificates. For every client and
# server stack:
#   trusted sessions with Basic256Sha256, Aes128_Sha256_RsaOaep and
#   Aes256_Sha256_RsaPss (Sign&Encrypt): expected ok;
#   a rogue server (unregistered certificate, port 4841) and a rogue client
#   (unregistered certificate): expected blocked, except on ip_forward.
# Endpoints accept any certificate, as in the formal model.
#
# Usage: run_interop.sh [--out DIR] [--variants LIST]
# no -e: a failing step (e.g. a certificate not written yet) must not stop the run
set -u
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$REPO/tests/TESTBEDS/interop_$(date +%Y%m%d_%H%M)"
VARIANTS="ip_forward,extraction_v2,sender_check_v2"
P4_IMAGE="${P4_IMAGE:-kathara/p4}"
PY_IMAGE="${PY_IMAGE:-loriringhio97/asyncua:v1}"
C_IMAGE="${C_IMAGE:-loriringhio97/open62541:v1}"
NET_IMAGE="${NET_IMAGE:-loriringhio97/opc-plc:v1}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    --variants) VARIANTS="$2"; shift 2 ;;
    -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
RESULTS="$OUT/results.jsonl"
: > "$RESULTS"
# shellcheck source=../lib_pkiota_tables.sh
source "$REPO/testbeds/lib_pkiota_tables.sh"
# shellcheck source=../lib_host_load.sh
source "$REPO/testbeds/lib_host_load.sh"
HOST_LOAD_STEP_SEC=10

log() { echo "[$(date -u +%FT%TZ)] $*" | tee -a "$OUT/run.log" >&2; }
LAB=""
x() { kathara exec -d "$LAB" "$@"; }
# xb DEVICE 'shell code': its output through a file of shared/ (kathara exec
# drops output chunks it cannot decode)
xb() {
  local d="$1" f="xb_${BASHPID}" rc
  shift
  x "$d" -- bash -lc "{ $*
} > /shared/$f.out 2> /shared/$f.err" >/dev/null 2>&1
  rc=$?
  cat "$LAB/shared/$f.out" 2>/dev/null
  rm -f "$LAB/shared/$f.out" "$LAB/shared/$f.err"
  return $rc
}
cleanup() { host_load_monitor_stop; [[ -n "$LAB" ]] && kathara lclean -d "$LAB" >/dev/null 2>&1 || true; }
trap cleanup EXIT

# name ip mac image collision-domain(A: port 1, B: port 2)
HOSTS="ca 10.0.0.11 00:00:0a:00:00:11 $PY_IMAGE A
cc 10.0.0.12 00:00:0a:00:00:12 $C_IMAGE A
sa 10.0.0.21 00:00:0a:00:00:21 $PY_IMAGE B
so 10.0.0.22 00:00:0a:00:00:22 $C_IMAGE B
sn 10.0.0.23 00:00:0a:00:00:23 $NET_IMAGE B"
POLICIES="Basic256Sha256 Aes128_Sha256_RsaOaep Aes256_Sha256_RsaPss"
py_policy() { case "$1" in Basic256Sha256) echo basic256sha256 ;; Aes128_Sha256_RsaOaep) echo aes128_sha256_rsaoaep ;; *) echo aes256_sha256_rsapss ;; esac; }

prepare_lab() { # VARIANT
  LAB="$OUT/lab_$1"
  rm -rf "$LAB"
  mkdir -p "$LAB/s1" "$LAB/shared/certs"
  cp "$REPO/testbeds/pkiota_e2e/shared/pkiota_ua.py" "$LAB/shared/"
  case "$1" in
    ip_forward) cp "$REPO/testbeds/1client_1server/s1/ip_forward.p4" "$LAB/s1/active.p4" ;;
    *) pkiota_flatten "$1" "$LAB/s1/active.p4" ;;
  esac
  {
    echo 's1[0]="A"'; echo 's1[1]="B"'; echo "s1[image]=\"$P4_IMAGE\""; echo 's1[cpus]="2"'; echo 's1[mem]="4g"'
    while read -r n ip mac img cd; do
      echo "$n[0]=\"$cd\""; echo "$n[image]=\"$img\""; echo "$n[cpus]=\"1\""; echo "$n[mem]=\"2g\""
    done <<< "$HOSTS"
  } > "$LAB/lab.conf"
  : > "$LAB/s1/commands.txt"
  while read -r n ip mac img cd; do
    {
      echo "ip link set eth0 address $mac"
      echo "ip addr add $ip/24 dev eth0"
      while read -r n2 ip2 mac2 _ _; do
        [[ "$n2" == "$n" ]] || echo "ip neigh replace $ip2 lladdr $mac2 dev eth0"
      done <<< "$HOSTS"
    } > "$LAB/$n.startup"
    echo "table_add dmac_forward forward_to_port $mac => $([[ $cd == A ]] && echo 1 || echo 2)" >> "$LAB/s1/commands.txt"
  done <<< "$HOSTS"
  cat > "$LAB/s1.startup" <<'EOF'
p4c active.p4 || exit 1
simple_switch -i 1@eth0 -i 2@eth1 --log-level off active.json > /shared/s1.log 2>&1 &
while ! pgrep simple_switch >/dev/null; do sleep 1; done
until simple_switch_CLI <<< "help" >/dev/null 2>&1; do sleep 1; done
simple_switch_CLI <<< "$(cat commands.txt)" > /shared/s1_commands.log 2>&1
touch /shared/s1.ready
EOF
}

uri_of() { openssl x509 -inform DER -in "$1" -noout -ext subjectAltName 2>/dev/null | grep -o 'URI:[^,]*' | head -1 | cut -c5-; }

record() { # VARIANT CLIENT SERVER CASE POLICY EXPECTED JSON
  local obs=fail
  [[ "$7" == *'"ok": true'* ]] && obs=ok
  printf '{"variant":"%s","client":"%s","server":"%s","case":"%s","policy":"%s","expected":"%s","observed":"%s","pass":%s,"detail":%s}\n' \
    "$1" "$2" "$3" "$4" "$5" "$6" "$obs" "$([[ $6 == "$obs" ]] && echo true || echo false)" "${7:-null}" >> "$RESULTS"
  log "$1 $2 -> $3 $4 $5: expected $6, observed $obs"
}

session() { # CLIENT_STACK SERVER_IP PORT CERT POLICY SERVER_URI
  local url="opc.tcp://$2:$3/"
  case "$1" in
    asyncua) xb ca "timeout 40 python3 /shared/pkiota_ua.py client --url $url --cert /shared/certs/$4.der --key /shared/certs/$4-key.pem --security-policy $(py_policy "$5") --read server ${6:+--server-uri $6} 2>/dev/null | grep '^{' | tail -1" ;;
    open62541) xb cc "timeout 40 pkiota_ua_c client $url /shared/certs/$4.der /shared/certs/$4-key.pem '$(uri_of "$LAB/shared/certs/$4.der")' 'http://opcfoundation.org/UA/SecurityPolicy#$5' 2>/dev/null | grep '^{' | tail -1" ;;
  esac
}

run_variant() {
  local v="$1"
  log "variant $v"
  prepare_lab "$v"
  kathara lclean -d "$LAB" >/dev/null 2>&1 || true
  kathara lstart -d "$LAB" --noterminals >> "$OUT/run.log" 2>&1
  host_load_monitor_start "$OUT/$v/host_load.txt" 2>/dev/null || { mkdir -p "$OUT/$v"; host_load_monitor_start "$OUT/$v/host_load.txt"; }
  for ((i = 0; i < 180; i++)); do [[ -e "$LAB/shared/s1.ready" ]] && break; sleep 1; done
  # certificates (RSA 2048, SubjectAltName URI)
  local c
  for c in client_py rogueclient_py client_c rogueclient_c; do
    xb ca "python3 /shared/pkiota_ua.py gencert --name $c --out /shared/certs --bits 2048" >> "$OUT/run.log"
  done
  for c in server_py rogueserver_py server_c rogueserver_c; do
    xb sa "python3 /shared/pkiota_ua.py gencert --name $c --out /shared/certs --bits 2048" >> "$OUT/run.log"
  done
  # servers: trusted on 4840, rogue on 4841
  xb sa "nohup python3 /shared/pkiota_ua.py server --cert /shared/certs/server_py.der --key /shared/certs/server_py-key.pem --port 4840 > /shared/sa_4840.log 2>&1 & disown
    nohup python3 /shared/pkiota_ua.py server --cert /shared/certs/rogueserver_py.der --key /shared/certs/rogueserver_py-key.pem --port 4841 > /shared/sa_4841.log 2>&1 & disown"
  xb so "nohup pkiota_ua_c server /shared/certs/server_c.der /shared/certs/server_c-key.pem 4840 '$(uri_of "$LAB/shared/certs/server_c.der")' > /shared/so_4840.log 2>&1 & disown
    nohup pkiota_ua_c server /shared/certs/rogueserver_c.der /shared/certs/rogueserver_c-key.pem 4841 '$(uri_of "$LAB/shared/certs/rogueserver_c.der")' > /shared/so_4841.log 2>&1 & disown"
  xb sn "cd /app && nohup ./opcplc --pn=4840 --aa --ap=/shared/opcplc_t/own --tp=/shared/opcplc_t/trusted --rp=/shared/opcplc_t/rejected --ip=/shared/opcplc_t/issuer > /shared/sn_4840.log 2>&1 & disown
    cd /app && nohup ./opcplc --pn=4841 --aa --ap=/shared/opcplc_r/own --tp=/shared/opcplc_r/trusted --rp=/shared/opcplc_r/rejected --ip=/shared/opcplc_r/issuer --wp=8081 > /shared/sn_4841.log 2>&1 & disown"
  local net_t="" net_r=""
  for ((i = 0; i < 120; i++)); do
    net_t="$(ls "$LAB"/shared/opcplc_t/own/certs/*.der 2>/dev/null | head -1)"
    net_r="$(ls "$LAB"/shared/opcplc_r/own/certs/*.der 2>/dev/null | head -1)"
    [[ -n "$net_t" && -n "$net_r" ]] && grep -q SERVER_READY "$LAB/shared/sa_4840.log" 2>/dev/null && break
    sleep 1
  done
  sleep 10   # OPC PLC: endpoints open some seconds after its certificate is written
  cp "$net_t" "$LAB/shared/certs/server_net.der"
  # trusted certificates in the tables
  if [[ "$v" != ip_forward ]]; then
    local cmds="$LAB/shared/pkiota_tables.commands"
    # shellcheck disable=SC2046
    pkiota_table_commands $(pkiota_sender_args "$v") "$LAB"/shared/certs/{client_py,client_c,server_py,server_c,server_net}.der > "$cmds"
    pkiota_apply_commands "$LAB" s1 "$cmds" /shared/pkiota_tables.commands "$OUT/tables_$v.log"
    pkiota_verify_tables "$LAB" s1 "$cmds" "$OUT/tables_$v.log" || log "table verification failed for $v"
  fi
  local net_uri net_ruri
  net_uri="$(uri_of "$net_t")"
  net_ruri="$(uri_of "$net_r")"
  local exp_rogue=fail
  [[ "$v" == ip_forward ]] && exp_rogue=ok
  local cl sv ip suri suri_r cert pol r
  for cl in asyncua open62541; do
    cert="client_py"; [[ $cl == open62541 ]] && cert="client_c"
    for sv in asyncua open62541 dotnet; do
      case "$sv" in
        asyncua) ip=10.0.0.21; suri=""; suri_r="" ;;
        open62541) ip=10.0.0.22; suri=""; suri_r="" ;;
        dotnet) ip=10.0.0.23; suri="$net_uri"; suri_r="$net_ruri" ;;
      esac
      for pol in $POLICIES; do
        r="$(session "$cl" "$ip" 4840 "$cert" "$pol" "$suri")"
        record "$v" "$cl" "$sv" trusted "$pol" ok "$r"
      done
      r="$(session "$cl" "$ip" 4841 "$cert" Basic256Sha256 "$suri_r")"
      record "$v" "$cl" "$sv" rogue_server Basic256Sha256 "$exp_rogue" "$r"
      r="$(session "$cl" "$ip" 4840 "rogue${cert}" Basic256Sha256 "$suri")"
      record "$v" "$cl" "$sv" rogue_client Basic256Sha256 "$exp_rogue" "$r"
    done
  done
  host_load_monitor_stop
  cp "$LAB"/shared/*.log "$OUT/$v/" 2>/dev/null || true
  kathara lclean -d "$LAB" >/dev/null 2>&1 || true
}

{
  echo "date=$(date -Is)"
  echo "git=$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null)$(git -C "$REPO" diff --quiet 2>/dev/null || echo +dirty)"
  for i in "$P4_IMAGE" "$PY_IMAGE" "$C_IMAGE" "$NET_IMAGE"; do
    echo "image $i $(docker image inspect --format '{{.Id}}' "$i" 2>/dev/null)"
  done
} > "$OUT/metadata.txt"
for v in ${VARIANTS//,/ }; do
  mkdir -p "$OUT/$v"
  run_variant "$v"
done
total="$(grep -c . "$RESULTS")"
passed="$(grep -c '"pass":true' "$RESULTS" || true)"
log "done: $passed/$total outcomes as expected"
[[ "$passed" -eq "$total" ]]

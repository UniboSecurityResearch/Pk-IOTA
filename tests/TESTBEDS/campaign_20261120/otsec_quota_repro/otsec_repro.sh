#!/usr/bin/env bash
# Reproduce the OT-Security lockout: run the lab with one P4 variant, record all
# TCP traffic at the OpenPLC port of s1 and, every 30 s, the per-source slot
# counters and the event counters of the switch.
# usage: otsec_repro.sh OUT_DIR [VARIANT] [DURATION_SEC]
set -u
R=/root/lorenzino/Pk-IOTA
LAB=$R/testbeds/ot-security-testbed/kathara-otsec-p4
OUT=$1
VAR=${2:-extraction_v2}
DUR=${3:-420}
mkdir -p "$OUT"
exec 9>"$R/.kathara.lock"
flock 9
cd "$LAB" || exit 1
kathara lclean -d "$LAB" >/dev/null 2>&1
./set_p4_variant.sh "$VAR" > "$OUT/variant.log" 2>&1
echo "[$(date -u +%T)] lstart" >> "$OUT/run.log"
timeout 300 kathara lstart -d "$LAB" --noterminals > "$OUT/lstart.log" 2>&1
echo "[$(date -u +%T)] lstart rc=$?" >> "$OUT/run.log"
cp "$OUT/thumbprints.commands" "$LAB/shared/thumbprints.commands"
kathara exec -d "$LAB" s1 -- sh -lc "simple_switch_CLI < /shared/thumbprints.commands" > "$OUT/thumbprints.log" 2>&1
kathara exec -d "$LAB" s1 -- sh -lc "nohup tcpdump -U -i eth5 -w /shared/repro_eth5.pcap tcp > /shared/repro_tcpdump.log 2>&1 &" > /dev/null 2>&1
{ echo "register_read MyIngress.src_slots"; for i in 6 16 17 23 27; do echo "counter_read MyIngress.pkiota_events $i"; done; } \
  > "$LAB/shared/repro_cmds.txt"
t=0
while [ "$t" -le "$DUR" ]; do
  {
    echo "== t=$t $(date -u +%T)"
    kathara exec -d "$LAB" s1 -- sh -lc "simple_switch_CLI < /shared/repro_cmds.txt" > "$OUT/cli.tmp" 2>&1
    grep -o 'src_slots=.*' "$OUT/cli.tmp" | tr ',' '\n' \
      | awk 'NR==1{sub("src_slots= *","")} {gsub(/ /,"")} $1!="0"{print "bucket", NR-1, $1}'
    grep -o 'pkiota_events\[[0-9]*\]=.*' "$OUT/cli.tmp"
  } >> "$OUT/counters.log"
  sleep 30
  t=$((t + 30))
done
kathara exec -d "$LAB" s1 -- sh -lc "pkill -INT tcpdump; sleep 2" > /dev/null 2>&1
cp "$LAB/shared/repro_eth5.pcap" "$OUT/" 2>/dev/null
cp "$LAB/shared/s1.log" "$OUT/" 2>/dev/null
kathara lclean -d "$LAB" >/dev/null 2>&1
rm -f "$LAB/shared/repro_eth5.pcap" "$LAB/shared/repro_tcpdump.log" "$LAB/shared/thumbprints.commands" \
  "$LAB/shared/repro_cmds.txt" "$OUT/cli.tmp"
echo "[$(date -u +%T)] done" >> "$OUT/run.log"

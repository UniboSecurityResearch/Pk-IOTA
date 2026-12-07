#!/usr/bin/env bash
# Host load of the timing campaigns, sourced by the overhead runners.
#
# On a shared host, other jobs inflate the switch latency: in November 2026
# MOTRA ip_forward went from 0.17 ms to 0.27-0.31 ms with 10-60 % of the CPUs
# busy with other jobs. Every capture unit records, once a minute
# (HOST_LOAD_STEP_SEC) and at its end, the busy CPU % of the host without the
# Kathara containers (the lab itself) in <unit>/host_load.txt. With
# HOST_IDLE_MAX_BUSY set (e.g. 3, run.sh --host-idle-max-busy), a unit also
#   - starts only after HOST_IDLE_MINUTES minutes in a row at or below it
#     (one minute right after a unit measured on an idle host);
#   - is measured again when more than HOST_LOAD_MAX_OVER_PCT % of its samples
#     were above it, at most HOST_IDLE_RETRIES times in all; after the last
#     attempt it is listed as failed, so the analyzers exclude it.
# The runner's own processes on the host (the kathara CLI) are counted as
# other load: 0.1-0.3 %, 1.5 % during the cert-size sessions.
# At every sample the monitor also appends, to containers.txt next to
# host_load.txt, the cumulative CPU time and the memory of every Kathara
# container ("<UTC> <name> cpu_us=<n> mem_bytes=<n>"): the resource use of
# the switches, controller and ledgers (Q3 of the paper).

: "${HOST_IDLE_MAX_BUSY:=}"
: "${HOST_IDLE_MINUTES:=5}"
: "${HOST_LOAD_MAX_OVER_PCT:=2}"
: "${HOST_IDLE_RETRIES:=10}"
: "${HOST_LOAD_STEP_SEC:=60}"
: "${KATHARA_DEVICE_PREFIX:=kathara}"
HOST_LOAD_MON_PID=""
HOST_LOAD_LAST_OK=0
HOST_LOAD_CONTAINERS=""

host_gate_enabled() { [[ -n "$HOST_IDLE_MAX_BUSY" ]]; }

# _kathara_cpu_us ARRAY: CPU time (us) of every running Kathara container, by id.
_kathara_cpu_us() {
  local -n _out="$1"
  local id f v
  _out=()
  for id in $(docker ps -q --no-trunc --filter "name=^${KATHARA_DEVICE_PREFIX}_" 2>/dev/null); do
    for f in "/sys/fs/cgroup/system.slice/docker-$id.scope/cpu.stat" "/sys/fs/cgroup/docker/$id/cpu.stat"; do
      if [[ -r "$f" ]] && read -r _ v < "$f"; then
        _out[$id]=$v
        break
      fi
    done
  done
}

# _kathara_resources FILE: one line per running Kathara container.
_kathara_resources() {
  local file="$1" id name base cpu mem ts
  [[ -n "$file" ]] || return 0
  ts="$(date -u +%FT%TZ)"
  while read -r id name; do
    for base in "/sys/fs/cgroup/system.slice/docker-$id.scope" "/sys/fs/cgroup/docker/$id"; do
      [[ -r "$base/cpu.stat" ]] || continue
      read -r _ cpu < "$base/cpu.stat" || cpu=0
      mem="$(cat "$base/memory.current" 2>/dev/null || echo 0)"
      echo "$ts $name cpu_us=$cpu mem_bytes=$mem"
      break
    done
  done < <(docker ps --no-trunc --format '{{.ID}} {{.Names}}' --filter "name=^${KATHARA_DEVICE_PREFIX}_" 2>/dev/null) >> "$file"
}

# _host_load_samples STEP COUNT OWNER: COUNT lines (0 = while the process OWNER
# lives), one every STEP s: "<UTC> other <busy>% total <busy>%". On SIGTERM it
# writes a last sample for the part of the step already elapsed, so a capture
# shorter than a step has a sample too.
_host_load_samples() {
  local step="$1" count="$2" owner="$3" n=0 last=0
  local tick_us t0 b0 t1 b1 w0 w1 dt k_us id other total
  local -A prev=() cur=()
  trap 'last=1' TERM
  tick_us=$((1000000 / $(getconf CLK_TCK)))
  read -r t0 b0 < <(awk '/^cpu /{print $2+$3+$4+$5+$6+$7+$8+$9, $2+$3+$4+$7+$8+$9}' /proc/stat)
  w0=${EPOCHREALTIME//[!0-9]/}
  _kathara_cpu_us prev
  while ((!last)); do
    ((last)) || sleep "$step" || :
    [[ "$count" -eq 0 ]] && ! kill -0 "$owner" 2>/dev/null && break
    read -r t1 b1 < <(awk '/^cpu /{print $2+$3+$4+$5+$6+$7+$8+$9, $2+$3+$4+$7+$8+$9}' /proc/stat)
    w1=${EPOCHREALTIME//[!0-9]/}
    _kathara_cpu_us cur
    # A last part shorter than 1 s only when the capture has no sample yet.
    ((last && n > 0 && w1 - w0 < 1000000)) && break
    ((t1 > t0)) || break
    k_us=0
    for id in "${!cur[@]}"; do
      [[ -n "${prev[$id]:-}" ]] && k_us=$((k_us + cur[$id] - prev[$id]))
    done
    dt=$(((t1 - t0) * tick_us))
    other=$((1000 * ((b1 - b0) * tick_us - k_us) / dt))
    ((other < 0)) && other=0
    total=$((1000 * (b1 - b0) / (t1 - t0)))
    printf '%s other %d.%d%% total %d.%d%%\n' "$(date -u +%FT%TZ)" \
      $((other / 10)) $((other % 10)) $((total / 10)) $((total % 10))
    _kathara_resources "$HOST_LOAD_CONTAINERS"
    t0=$t1 b0=$b1 w0=$w1
    prev=()
    for id in "${!cur[@]}"; do prev[$id]=${cur[$id]}; done
    n=$((n + 1))
    [[ "$count" -gt 0 && "$n" -ge "$count" ]] && break
  done
  return 0
}

# host_load_monitor_start FILE: sample the host load into FILE until
# host_load_monitor_stop, or until the calling (sub)shell exits.
host_load_monitor_start() {
  # $BASHPID of the caller: expanded in the background job, it would be the
  # job's own PID and the sampling would never end.
  local owner="$BASHPID"
  host_load_monitor_stop
  : > "$1"
  HOST_LOAD_CONTAINERS="$(dirname "$1")/containers.txt"
  : > "$HOST_LOAD_CONTAINERS"
  _kathara_resources "$HOST_LOAD_CONTAINERS"
  _host_load_samples "$HOST_LOAD_STEP_SEC" 0 "$owner" >> "$1" 2>/dev/null &
  HOST_LOAD_MON_PID=$!
}

host_load_monitor_stop() {
  [[ -n "$HOST_LOAD_MON_PID" ]] || return 0
  local i
  # SIGTERM makes it write the last sample once its sleep ends: end the sleep
  # too, again until it exits, in case it was starting one; SIGKILL after 5 s.
  kill "$HOST_LOAD_MON_PID" 2>/dev/null || true
  for ((i = 0; i < 50; i++)); do
    pkill -P "$HOST_LOAD_MON_PID" sleep 2>/dev/null || true
    kill -0 "$HOST_LOAD_MON_PID" 2>/dev/null || break
    sleep 0.1
  done
  kill -KILL "$HOST_LOAD_MON_PID" 2>/dev/null || true
  wait "$HOST_LOAD_MON_PID" 2>/dev/null || true
  HOST_LOAD_MON_PID=""
  HOST_LOAD_CONTAINERS=""
}

# host_wait_idle: return after HOST_IDLE_MINUTES minutes in a row with the
# other load at or below HOST_IDLE_MAX_BUSY %; right after a unit measured on
# an idle host, after one such minute (immediately without the gate).
host_wait_idle() {
  host_gate_enabled || return 0
  local need=$HOST_IDLE_MINUTES ok=0 busy=0 line pct
  ((HOST_LOAD_LAST_OK)) && need=1
  while ((ok < need)); do
    line="$(_host_load_samples 60 1 0)"
    pct="${line#* other }"
    pct="${pct%%%*}"
    if awk -v a="$pct" -v b="$HOST_IDLE_MAX_BUSY" 'BEGIN { exit !(a + 0 <= b + 0) }'; then
      ok=$((ok + 1))
    else
      ((busy % 30 == 0)) && echo "  host busy with other jobs ($pct% > $HOST_IDLE_MAX_BUSY%): waiting for an idle host"
      need=$HOST_IDLE_MINUTES ok=0
      busy=$((busy + 1))
    fi
  done
  ((busy > 0)) && echo "  host idle again after $busy busy minute(s)"
  return 0
}

# host_load_ok FILE: print the load summary of a unit; fail when the gate is on
# and more than HOST_LOAD_MAX_OVER_PCT % of the samples were above it.
host_load_ok() {
  [[ -f "$1" ]] || return 0
  awk -v max="${HOST_IDLE_MAX_BUSY:-0}" -v frac="$HOST_LOAD_MAX_OVER_PCT" -v gate="${HOST_IDLE_MAX_BUSY:+1}" -v step="$HOST_LOAD_STEP_SEC" '
    { x = $3; sub(/%/, "", x); n++; s += x; if (x + 0 > m) m = x + 0; if (gate && x + 0 > max + 0) o++ }
    END {
      printf "  host load during the capture: %d samples of %s s, other jobs mean %.1f%% max %.1f%%", n, step, (n ? s / n : 0), m
      if (gate) printf ", %d above %s%%", o, max
      printf "\n"
      exit !(!gate || 100 * o <= frac * n)
    }' "$1"
}

# host_gated_unit UNIT_DIR CMD...: run CMD (one capture unit, in a subshell,
# which writes UNIT_DIR/host_load.txt) on an idle host; measure it again while
# its host load is too high. 0: done, 1: CMD failed, 2: still loaded after
# HOST_IDLE_RETRIES attempts.
host_gated_unit() {
  local dir="$1" attempt=1
  shift
  while :; do
    host_wait_idle
    HOST_LOAD_LAST_OK=0
    ("$@") || return 1
    host_load_ok "$dir/host_load.txt" && HOST_LOAD_LAST_OK=1 && return 0
    if ((attempt >= HOST_IDLE_RETRIES)); then
      echo "  host still busy with other jobs after $attempt attempt(s): unit listed as failed" >&2
      return 2
    fi
    attempt=$((attempt + 1))
    echo "  measuring the unit again (attempt $attempt/$HOST_IDLE_RETRIES): other jobs during the capture"
    rm -rf "$dir"
  done
}

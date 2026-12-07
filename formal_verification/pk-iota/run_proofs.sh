#!/usr/bin/env bash
# Run every Tamarin configuration of the Pk-IOTA formal analysis and collect
# the per-lemma results in one table.
#
# Usage: ./run_proofs.sh [--out DIR] [--timeout SECONDS] [--jobs N]
#                        [--mem SIZE] [--retry-mem SIZE] [--threads N] [CONFIG...]
#   CONFIG is one of the names listed in CONFIGS below (default: all).
#   Each lemma runs in its own tamarin-prover process, capped at --mem heap
#   (GHC RTS -M, default 4g) and --threads cores; --jobs processes run at a
#   time (default 2). Peak memory is therefore about jobs x mem. Lemmas that
#   exhaust the heap are run again at the end, one at a time, with
#   --retry-mem (default 16g; 0 disables the retry).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="$SCRIPT_DIR/results"
TIMEOUT_S=3600
JOBS=2
MEM=4g
RETRY_MEM=16g
THREADS=2

# name | theory file | tamarin flags
CONFIGS=(
  "pkiota_receiver|pk-iota.spthy|"
  "pkiota_fail_open|pk-iota.spthy|-D=FAIL_OPEN"
  "baseline|pk-iota.spthy|-D=BASELINE"
  "pkiota_sender_check|pk-iota.spthy|-D=SENDER_CHECK"
  "pkiota_receiver_tap|pk-iota.spthy|-D=TAP"
  "pkiota_sender_check_tap|pk-iota.spthy|-D=SENDER_CHECK -D=TAP"
  "gds|gds.spthy|"
)

usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; }

SELECTED=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) OUT_DIR="$2"; shift 2 ;;
    --timeout) TIMEOUT_S="$2"; shift 2 ;;
    --jobs) JOBS="$2"; shift 2 ;;
    --mem) MEM="$2"; shift 2 ;;
    --retry-mem) RETRY_MEM="$2"; shift 2 ;;
    --threads) THREADS="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    *) SELECTED+=("$1"); shift ;;
  esac
done

command -v tamarin-prover >/dev/null || { echo "tamarin-prover not found" >&2; exit 1; }
command -v maude >/dev/null || { echo "maude not found" >&2; exit 1; }
mkdir -p "$OUT_DIR"
tamarin-prover --version 2>&1 | grep -E "tamarin-prover|Maude|unsupported" > "$OUT_DIR/versions.txt" || true

selected() {
  local name="$1" s
  [[ ${#SELECTED[@]} -eq 0 ]] && return 0
  for s in "${SELECTED[@]}"; do [[ "$s" == "$name" ]] && return 0; done
  return 1
}

# Expected value "falsified-by:WITNESS": the all-traces search of the lemma
# does not terminate; it is not run, and it counts as falsified when the
# exists-trace WITNESS of the same configuration is verified.
witness_of() { # witness_of CONFIG LEMMA
  [[ -f "$SCRIPT_DIR/expected_results.csv" ]] || return 0
  awk -F, -v c="$1" -v l="$2" '$1 == c && $2 == l && $3 ~ /^falsified-by:/ {sub(/^falsified-by:/, "", $3); print $3}' \
    "$SCRIPT_DIR/expected_results.csv"
}

lemmas_of() {
  sed -nE 's/^lemma ([A-Za-z0-9_]+):.*/\1/p' "$SCRIPT_DIR/$1"
}

run_lemma() {
  local name="$1" file="$2" flags="$3" lemma="$4" mem="${5:-$MEM}"
  local log="$OUT_DIR/$name/$lemma.txt"
  local rc=0
  # shellcheck disable=SC2086
  ( cd "$SCRIPT_DIR" && timeout "$TIMEOUT_S" \
      tamarin-prover +RTS -M"$mem" -N"$THREADS" -RTS --prove="$lemma" $flags "$file" ) \
    > "$log" 2>&1 || rc=$?
  echo "exit=$rc mem=$mem" >> "$log"
  case "$rc" in
    0) ;;
    124) echo "[$name] $lemma: TIMEOUT after ${TIMEOUT_S}s" >&2 ;;
    251) echo "[$name] $lemma: heap exhausted at $mem" >&2
         echo "$name|$file|$flags|$lemma" >> "$OUT_DIR/.heap_exhausted" ;;
    *) echo "[$name] $lemma: tamarin-prover exited with rc=$rc (see $log)" >&2 ;;
  esac
}

active=0
rm -f "$OUT_DIR/.heap_exhausted"
for entry in "${CONFIGS[@]}"; do
  IFS='|' read -r name file flags <<< "$entry"
  selected "$name" || continue
  mkdir -p "$OUT_DIR/$name"
  echo "[$name] tamarin-prover --prove=<lemma> $flags $file"
  while read -r lemma; do
    w="$(witness_of "$name" "$lemma")"
    if [[ -n "$w" ]]; then
      echo "not run: settled by the exists-trace witness $w" > "$OUT_DIR/$name/$lemma.txt"
      continue
    fi
    run_lemma "$name" "$file" "$flags" "$lemma" &
    active=$((active + 1))
    if [[ $active -ge $JOBS ]]; then
      wait -n || true
      active=$((active - 1))
    fi
  done < <(lemmas_of "$file")
done
wait || true

# Lemmas that ran out of heap: once more, alone, with more memory.
if [[ -s "$OUT_DIR/.heap_exhausted" && "$RETRY_MEM" != 0 ]]; then
  mv "$OUT_DIR/.heap_exhausted" "$OUT_DIR/.retry"
  while IFS='|' read -r name file flags lemma; do
    echo "[$name] $lemma: retry with $RETRY_MEM"
    run_lemma "$name" "$file" "$flags" "$lemma" "$RETRY_MEM"
  done < "$OUT_DIR/.retry"
  rm -f "$OUT_DIR/.retry"
fi

# Per-lemma summary: config,lemma,type,result,steps
summary="$OUT_DIR/summary.csv"
echo "config,lemma,type,result,steps" > "$summary"
status=0
for entry in "${CONFIGS[@]}"; do
  IFS='|' read -r name file _ <<< "$entry"
  selected "$name" || continue
  while read -r lemma; do
    log="$OUT_DIR/$name/$lemma.txt"
    if grep -q "wellformedness check failed" "$log"; then
      echo "[$name] wellformedness check FAILED (see $log)" >&2
      status=1
    fi
    row="$(sed -n '/summary of summaries/,$p' "$log" \
      | sed -nE "s/^ +($lemma) \((all-traces|exists-trace)\): (verified|falsified - found trace|falsified - no trace found|analysis incomplete) \(([0-9]+) steps\).*/\1,\2,\3,\4/p" \
      | sed -E 's/falsified - (found trace|no trace found)/falsified/; s/analysis incomplete/incomplete/')"
    w="$(witness_of "$name" "$lemma")"
    if [[ -n "$w" ]]; then
      if grep -qE "^ +$w \(exists-trace\): verified" "$OUT_DIR/$name/$w.txt" 2>/dev/null; then
        row="$lemma,all-traces,falsified,witness:$w"
      else
        row="$lemma,all-traces,no-result,witness:$w"
      fi
    fi
    if [[ -z "$row" ]]; then
      row="$lemma,,no-result,"
    fi
    case "$row" in *,incomplete,*|*,no-result,*) status=1 ;; esac
    echo "$name,$row" >> "$summary"
  done < <(lemmas_of "$file")
done

column -s, -t < "$summary"

# Every lemma must reach the outcome reported in the paper.
expected="$SCRIPT_DIR/expected_results.csv"
if [[ -f "$expected" ]]; then
  mismatches=0
  while IFS=, read -r name lemma want; do
    [[ "$name" == "config" ]] && continue
    selected "$name" || continue
    got="$(awk -F, -v c="$name" -v l="$lemma" '$1 == c && $2 == l {print $4}' "$summary")"
    want="${want%%-by:*}"
    if [[ "$got" != "$want" ]]; then
      echo "MISMATCH [$name] $lemma: expected $want, got ${got:-no result}" >&2
      mismatches=$((mismatches + 1))
    fi
  done < "$expected"
  if [[ $mismatches -eq 0 ]]; then
    echo "All results match $(basename "$expected")."
  else
    status=1
  fi
fi
exit "$status"

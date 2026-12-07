#!/usr/bin/env bash
# Run run_pkiota_e2e.sh for every ledger and P4 variant, one lab at a time,
# then summarise with analyze_pkiota_e2e.py.
#
# Usage: run_matrix.sh [--out DIR] [--ledgers "file evm move"]
#                      [--variants "extraction_v2 sender_check sender_check_v2 extraction ip_forward"]
#                      [--prop N] [--prop-variant "extraction_v2 sender_check_v2"]
#   --prop N  issue+revoke propagation samples, only in the runs of the
#             --prop-variant list (the ledger part does not depend on the
#             switch program; what the controller writes does)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
OUT="$REPO/tests/TESTBEDS/pkiota_e2e_$(date +%Y%m%d_%H%M%S)"
LEDGERS="file evm move"
VARIANTS="extraction_v2 sender_check sender_check_v2 extraction ip_forward"
PROP=0
PROP_VARIANT=extraction_v2
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    --ledgers) LEDGERS="$2"; shift 2 ;;
    --variants) VARIANTS="$2"; shift 2 ;;
    --prop) PROP="$2"; shift 2 ;;
    --prop-variant) PROP_VARIANT="$2"; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
mkdir -p "$OUT"
status=0
for ledger in $LEDGERS; do
  for variant in $VARIANTS; do
    prop=0
    [[ " $PROP_VARIANT " == *" $variant "* ]] && prop="$PROP"
    echo "=== $ledger / $variant (prop $prop)"
    "$HERE/run_pkiota_e2e.sh" --ledger "$ledger" --variant "$variant" --prop "$prop" \
      --out "$OUT/${ledger}_${variant}" > "$OUT/${ledger}_${variant}.console.log" 2>&1 || status=1
    tail -1 "$OUT/${ledger}_${variant}.console.log"
  done
done
python3 "$HERE/analyze_pkiota_e2e.py" "$OUT" > "$OUT/summary.txt" 2>&1 || status=1
cat "$OUT/summary.txt"
exit "$status"

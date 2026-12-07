#!/usr/bin/env bash
# P1: packet-level security tests of the Pk-IOTA P4 variants on bmv2.
# Runs p4sec.py in a throwaway kathara/p4 container (2 CPUs, 4 GB) with two
# veth pairs; results go to tests/TESTBEDS/p4_security_<date>/.
#
# Usage: run_p4_security_tests.sh [--out DIR] [--image IMAGE] [-- p4sec.py options]
#   e.g. run_p4_security_tests.sh -- --variants extraction_v2 --cases split_mss536_denied --debug-log
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$REPO/tests/TESTBEDS/p4_security_$(date +%Y%m%d)"
IMAGE="kathara/p4:latest"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    --image) IMAGE="$2"; shift 2 ;;
    --) shift; break ;;
    -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) break ;;
  esac
done
mkdir -p "$OUT"
docker image inspect "$IMAGE" --format '{{.Id}} {{.RepoDigests}}' > "$OUT/image.txt"
docker rm -f pkiota-p4-sec >/dev/null 2>&1 || true
docker run --rm --name pkiota-p4-sec --cpus 2 --memory 4g \
  --cap-add NET_ADMIN --cap-add NET_RAW \
  --sysctl net.ipv6.conf.all.disable_ipv6=1 --sysctl net.ipv6.conf.default.disable_ipv6=1 \
  -e PYTHONDONTWRITEBYTECODE=1 \
  -v "$REPO":/repo:ro -v "$OUT":/out \
  --entrypoint python3 "$IMAGE" /repo/testbeds/p4tests/p4sec.py --repo /repo --out /out "$@" \
  < /dev/null 2>&1 | tee "$OUT/run.log"
exit "${PIPESTATUS[0]}"

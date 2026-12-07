#!/usr/bin/env bash
# Compile the Pk-IOTA v2 variants into build/<variant>.json and
# build/<variant>.p4info.txtpb. Needs p4c-bm2-ss (e.g. inside kathara/p4):
#   docker run --rm -v "$PWD":/w -w /w --entrypoint bash kathara/p4 ./build.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
mkdir -p build
for v in "${@:-extraction_v2 sender_check sender_check_v2}"; do
  for variant in $v; do
    p4c-bm2-ss --p4runtime-files "build/$variant.p4info.txtpb" -o "build/$variant.json" "$variant.p4"
    echo "built build/$variant.json build/$variant.p4info.txtpb"
  done
done

#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib_pkiota_tables.sh
source "$SCRIPT_DIR/../../lib_pkiota_tables.sh"

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 ip_forward|opcua_forward|forward|extraction|extraction_v2|sender_check|sender_check_v2" >&2
  exit 1
fi

variant="$1"
case "$variant" in
  ip_forward)
    cp "$SCRIPT_DIR/s1/ip_forward.p4" "$SCRIPT_DIR/s1/active.p4"
    canonical="ip_forward"
    ;;
  forward|opcua_forward)
    cp "$SCRIPT_DIR/s1/forward.p4" "$SCRIPT_DIR/s1/active.p4"
    canonical="opcua_forward"
    ;;
  extraction)
    cp "$SCRIPT_DIR/s1/opcua_extraction.p4" "$SCRIPT_DIR/s1/active.p4"
    canonical="extraction"
    ;;
  extraction_v2|sender_check|sender_check_v2)
    # fail-closed variants: testbeds/p4src (one self-contained file)
    pkiota_flatten "$variant" "$SCRIPT_DIR/s1/active.p4"
    canonical="$variant"
    ;;
  *)
    echo "Invalid variant: $variant" >&2
    exit 1
    ;;
esac

echo "Switched active P4 program to: $canonical"

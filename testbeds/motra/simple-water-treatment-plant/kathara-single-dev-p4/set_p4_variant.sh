#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../../lib_pkiota_tables.sh
source "$LAB_DIR/../../../lib_pkiota_tables.sh"

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 ip_forward|opcua_forward|forward|extraction|extraction_v2|sender_check|sender_check_v2" >&2
  exit 1
fi

variant="$1"
src=""
case "$variant" in
  ip_forward)
    src="ip_forward.p4"
    canonical="ip_forward"
    ;;
  forward|opcua_forward)
    src="forward.p4"
    canonical="opcua_forward"
    ;;
  extraction)
    src="opcua_extraction.p4"
    canonical="extraction"
    ;;
  extraction_v2|sender_check|sender_check_v2)
    canonical="$variant"
    ;;
  *)
    echo "Invalid variant: $variant (expected ip_forward|opcua_forward|forward|extraction|extraction_v2|sender_check|sender_check_v2)" >&2
    exit 1
    ;;
esac

for sw in s_it s_plc s_ot s_lsensor; do
  if [[ -n "$src" ]]; then
    cp "$LAB_DIR/$sw/$src" "$LAB_DIR/$sw/active.p4"
  else
    # fail-closed variants: testbeds/p4src (one self-contained file)
    pkiota_flatten "$variant" "$LAB_DIR/$sw/active.p4"
  fi
done

echo "Selected P4 variant: $canonical (copied to active.p4 on all switches)"

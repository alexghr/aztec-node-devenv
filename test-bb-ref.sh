#!/usr/bin/env bash
set -euo pipefail
exec "$(dirname -- "${BASH_SOURCE[0]}")/dev.sh" bash -c '
  set -euo pipefail
  "$AZTEC_DEVENV_ROOT/scripts/build-bb-ref.sh"
  export CRS_PATH="${CRS_PATH:-$AZTEC_DEVENV_ROOT/.state/bb-ref-test/crs}"
  if [[ ! -s "$CRS_PATH/bn254_g1.dat" || ! -s "$CRS_PATH/grumpkin_g1_v2.flat.dat" ]]; then
    "$AZTEC_DEVENV_ROOT/bb-ref/tools/fetch_crs.sh" 20
  fi
  npm install --prefix "$AZTEC_DEVENV_ROOT/.state/bb-ref-test" \
    --no-save --package-lock=false --ignore-scripts --omit=dev --omit=optional \
    @aztec-foundation/bb.js@6.0.0
  exec node --test "$AZTEC_DEVENV_ROOT/scripts/test-bb-ref.mjs"
'

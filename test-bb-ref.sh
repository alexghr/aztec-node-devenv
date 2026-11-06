#!/usr/bin/env bash
set -euo pipefail
exec "$(dirname -- "${BASH_SOURCE[0]}")/dev.sh" bash -c '
  set -euo pipefail
  "$AZTEC_DEVENV_ROOT/scripts/build-bb-ref.sh"
  npm install --prefix "$AZTEC_DEVENV_ROOT/.state/bb-ref-test" \
    --no-save --package-lock=false --ignore-scripts --omit=dev --omit=optional \
    @aztec-foundation/bb.js@6.0.0 @aztec-foundation/bb-avm-sim@6.0.0
  exec node --test "$AZTEC_DEVENV_ROOT/scripts/test-bb-ref.mjs"
'

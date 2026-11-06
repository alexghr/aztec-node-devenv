#!/usr/bin/env bash
set -euo pipefail
exec "$(dirname -- "${BASH_SOURCE[0]}")/dev.sh" bash -c \
  'exec "$AZTEC_DEVENV_ROOT/scripts/build-bb-ref.sh" "$@"' bash "$@"

#!/usr/bin/env bash
set -euo pipefail
exec "$(dirname -- "${BASH_SOURCE[0]}")/dev.sh" bash -c \
  'cd "$AZTEC_DEVENV_ROOT/bb-ref" && exec cargo build --release --locked "$@"' bash "$@"

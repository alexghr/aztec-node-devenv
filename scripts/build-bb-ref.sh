#!/usr/bin/env bash
set -euo pipefail
cd "$AZTEC_DEVENV_ROOT/bb-ref"
exec cargo build --release --locked "$@"

#!/usr/bin/env bash
set -euo pipefail
cd "$AZTEC_DEVENV_ROOT/bb-ref"
git submodule update --init --depth 1 pin/aztec-packages
bb_source=${AZTEC_REPO:-$PWD/pin/aztec-packages}
library="$bb_source/barretenberg/cpp/build-avm-sim/lib/libbb-avm-sim.a"
library_inputs=$(
  {
    git -C "$bb_source" rev-parse HEAD
    git -C "$bb_source" diff --binary HEAD
    cat pin/bb-avm-sim.patch pin/build.sh
    zig version
  } | git hash-object --stdin
)
if [[ ! -f "$library" || $(cat "$library.inputs" 2>/dev/null || true) != "$library_inputs" ]]; then
  ./pin/build.sh --avm-lib
  printf '%s\n' "$library_inputs" > "$library.inputs"
fi
exec cargo build --release --locked --features bb-avm --bin bb-ref "$@"

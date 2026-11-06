#!/usr/bin/env bash
set -euo pipefail

export AZTEC_DEVENV_ROOT
AZTEC_DEVENV_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
exec nix --extra-experimental-features 'nix-command flakes' develop "$AZTEC_DEVENV_ROOT" \
  --command bash "$AZTEC_DEVENV_ROOT/scripts/enter.sh" "$@"

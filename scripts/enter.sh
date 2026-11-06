#!/usr/bin/env bash
set -euo pipefail

checkout="$AZTEC_DEVENV_ROOT/aztec-node"
revision=$(cat "$AZTEC_DEVENV_ROOT/aztec-node.rev")
if [[ ! -e "$checkout" ]]; then
  git clone --filter=blob:none --no-checkout https://github.com/aztec-labs-eng/aztec-node.git "$checkout"
  git -C "$checkout" checkout --detach "$revision"
fi
if [[ ! -d "$checkout/.git" && ! -f "$checkout/.git" ]]; then
  echo "$checkout exists but is not a Git checkout." >&2
  exit 1
fi
if [[ $(git -C "$checkout" rev-parse HEAD) != "$revision" ]]; then
  echo "Expected aztec-node at $revision; the existing checkout has been left untouched." >&2
  exit 1
fi

while IFS= read -r patch; do
  [[ -z "$patch" || "$patch" == \#* ]] && continue
  patch="$AZTEC_DEVENV_ROOT/patches/$patch"
  if git -C "$checkout" apply --reverse --check "$patch" 2>/dev/null; then
    continue
  fi
  git -C "$checkout" apply --check "$patch"
  git -C "$checkout" apply "$patch"
done < "$AZTEC_DEVENV_ROOT/patches/series"

cd "$checkout"
./bootstrap.sh init
if (( $# )); then
  exec "$@"
fi
exec bash --norc -i

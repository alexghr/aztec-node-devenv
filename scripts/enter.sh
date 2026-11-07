#!/usr/bin/env bash
set -euo pipefail

prepare_checkout() {
  local name=$1 url=$2 checkout revision
  checkout="$AZTEC_DEVENV_ROOT/$name"
  revision=$(cat "$AZTEC_DEVENV_ROOT/$name.rev")
  if [[ ! -e "$checkout" ]]; then
    git clone --filter=blob:none --no-checkout "$url" "$checkout"
    git -C "$checkout" checkout --detach "$revision"
  fi
  if [[ ! -d "$checkout/.git" && ! -f "$checkout/.git" ]]; then
    echo "$checkout exists but is not a Git checkout." >&2
    exit 1
  fi
  if [[ $(git -C "$checkout" rev-parse HEAD) != "$revision" ]]; then
    echo "Expected $name at $revision; the existing checkout has been left untouched." >&2
    exit 1
  fi
}

prepare_checkout aztec-node https://github.com/aztec-labs-eng/aztec-node.git
prepare_checkout bb-ref https://github.com/charlielye/bb-ref.git
rustup override set --path "$AZTEC_DEVENV_ROOT/bb-ref" bb-ref-1.91.0

apply_series() {
  local checkout=$1 patch_dir=$2 patch
  patch_dir="$AZTEC_DEVENV_ROOT/patches/$patch_dir"
  while IFS= read -r patch; do
    [[ -z "$patch" || "$patch" == \#* ]] && continue
    patch="$patch_dir/$patch"
    if git -C "$checkout" apply --reverse --check "$patch" 2>/dev/null; then
      continue
    fi
    git -C "$checkout" apply --check "$patch"
    git -C "$checkout" apply "$patch"
  done < "$patch_dir/series"
}

apply_series "$AZTEC_DEVENV_ROOT/bb-ref" bb-ref
checkout="$AZTEC_DEVENV_ROOT/aztec-node"
apply_series "$checkout" aztec-node

cd "$checkout"
git submodule update --init --recursive --depth 1
if (( $# )); then
  exec "$@"
fi
exec bash --norc -i

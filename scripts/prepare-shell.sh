#!/usr/bin/env bash

export AZTEC_DEVENV_ROOT="${AZTEC_DEVENV_ROOT:-$PWD}"
export RUSTUP_HOME="$AZTEC_DEVENV_ROOT/.state/rustup"
export CARGO_HOME="$AZTEC_DEVENV_ROOT/.state/cargo"
export COREPACK_HOME="$AZTEC_DEVENV_ROOT/.state/corepack"
# Directory overrides select each checkout's pinned compiler.
unset RUSTUP_TOOLCHAIN
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
export PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1
export MAKE_JOBS="${MAKE_JOBS:-2}"
export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-$MAKE_JOBS}"
export CMAKE_BUILD_PARALLEL_LEVEL="${CMAKE_BUILD_PARALLEL_LEVEL:-$MAKE_JOBS}"
export PARALLELISM="${PARALLELISM:-$MAKE_JOBS}"
export RAYON_NUM_THREADS="${RAYON_NUM_THREADS:-$MAKE_JOBS}"
export HARDWARE_CONCURRENCY="${HARDWARE_CONCURRENCY:-$MAKE_JOBS}"
export PARALLEL="${PARALLEL:---jobs $MAKE_JOBS}"
export NODE_OPTIONS="${NODE_OPTIONS:---max-old-space-size=8192}"

mkdir -p "$RUSTUP_HOME" "$CARGO_HOME" "$COREPACK_HOME"
if ! rustup run 1.89.0 rustc --version >/dev/null 2>&1; then
  rustup toolchain install 1.89.0 --profile minimal --component rustfmt \
    --target wasm32-unknown-unknown,wasm32-wasip1 || return 1
fi
if ! rustup run 1.91.0 rustc --version >/dev/null 2>&1; then
  rustup toolchain install 1.91.0 --profile minimal --component rustfmt || return 1
fi
rustup override set --path "$AZTEC_DEVENV_ROOT" 1.89.0 || return 1
ulimit -n 65536

#!/usr/bin/env bash

export AZTEC_DEVENV_ROOT="${AZTEC_DEVENV_ROOT:-$PWD}"
export RUSTUP_HOME="$AZTEC_DEVENV_ROOT/.state/rustup"
export CARGO_HOME="$AZTEC_DEVENV_ROOT/.state/cargo"
export COREPACK_HOME="$AZTEC_DEVENV_ROOT/.state/corepack"
export BB_BINARY_PATH="$AZTEC_DEVENV_ROOT/scripts/bb"
export BB_AVM_SIM_PATH="$AZTEC_DEVENV_ROOT/scripts/bb-avm-sim"
# Directory overrides select each checkout's pinned compiler.
unset RUSTUP_TOOLCHAIN
export RUSTUP_AUTO_INSTALL=0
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
rustup toolchain link aztec-node-1.89.0 "$AZTEC_NODE_RUST_TOOLCHAIN" || return 1
rustup toolchain link bb-ref-1.91.0 "$BB_REF_RUST_TOOLCHAIN" || return 1
rustup override set --path "$AZTEC_DEVENV_ROOT" aztec-node-1.89.0 || return 1
ulimit -n 65536

# aztec-node-devenv

A Nix development shell for [aztec-node](https://github.com/aztec-labs-eng/aztec-node/)
and [bb-ref](https://github.com/charlielye/bb-ref).

The native v6 `bb`/`bb-avm` tools are replaced with Rust bb-ref, including its AVM
prover, verifier, and circuit checker. **The node does not currently build or run
with this replacement**: bb-ref lacks `aztec_process` and the node's batch Chonk
verification API. AVM simulation and trace generation use C++, as required by
bb-ref's `bb-avm` feature. Supported operations can be exercised independently
through the v6 client (see below).

## Getting started

On Ubuntu or macOS (Apple Silicon) with
[Nix](https://nixos.org/download/) installed:

```sh
./dev.sh
./bootstrap.sh
```

`dev.sh` clones `aztec-node/` and `bb-ref/` if they are missing, checks the revisions
in `aztec-node.rev` and `bb-ref.rev`, applies `patches/aztec-node/series` to the node
and `patches/bb-ref/series` to bb-ref,
initializes the node's submodules, and opens Bash inside `aztec-node/`.
Existing checkouts must be at their pinned revisions; local
changes are preserved, and conflicting patches stop setup. Exit the shell with
`exit`. To run a command without an interactive shell:

```sh
./dev.sh ./bootstrap.sh check
./dev.sh make yarn-project
```

This repository's `./bootstrap.sh` runs the upstream root bootstrap through the
same shell. It also forwards arguments, for example `./bootstrap.sh check`.

The flake locks Nix packages and provides the build tools, Foundry 1.8.5 and WASI
SDK 27.0, using native binaries for each platform. The locked `rust-overlay` input
provides Rust 1.89.0 for the node (including its Wasm targets) and 1.91.0 for bb-ref
in the Nix store. Rustup links these toolchains and selects them through directory
overrides when moving between checkouts; automatic Rustup downloads are disabled.
Rustup's links, Cargo caches and Corepack state stay under `.state/`; checkout
dependencies and build outputs stay in `aztec-node/` and `bb-ref/`. Upstream tools
also use their normal caches under `$HOME`.
Setup and builds need network access for Nix substitutes and sources,
Yarn, npm packages, Noir releases, Cargo dependencies, and build artifacts.

Build concurrency defaults to two jobs. Override `MAKE_JOBS`, `PARALLELISM`,
`RAYON_NUM_THREADS`, or `HARDWARE_CONCURRENCY` for larger machines. Docker image
builds and container-based tests need a working Docker daemon.
Browser downloads are skipped during dependency installation; browser tests
also need `yarn playwright install` and Playwright's Ubuntu runtime libraries.

Upstream patches are grouped in `patches/aztec-node/` and `patches/bb-ref/`, each
with its own `series` file and consecutive numbering from `0001`. The WASI
patch lets upstream use `WASI_SDK_PATH` instead of requiring a privileged
installation under `/opt`. The toolchain patch builds bb-ref and links both
`labs-aztec-toolchain/bin/bb` and `bin/bb-avm` to `scripts/bb`, preserving the Noir
pin. Toolchain artifact caching is disabled because the Rust provider lives
outside the node checkout's cache inputs. C++ foundation mode is rejected.

The default node revision is the `v6.0.0` release,
[`d2e67c1d938f`](https://github.com/aztec-labs-eng/aztec-node/tree/d2e67c1d938f06a6476dd7d4bd01e73771923dd1), reviewed
on 2026-11-06. Requirements may change with the upstream revision.

## Working on aztec-node

The main development areas are `yarn-project/` (the TypeScript node, client SDK,
PXE, sequencer, and prover) and `noir-projects/` (Noir contract libraries).

The entrypoint prepares the checkout and its dependencies. Inside its shell:

```sh
./bootstrap.sh check
make yarn-project
```

The entrypoint initializes submodules before running upstream commands. The v6.0.0
release vendors the required `ci3/` scripts. `check` verifies dependencies; it does not
install them. `make yarn-project` builds the TypeScript packages and their Noir
and toolchain prerequisites. See the upstream
[build targets](https://github.com/aztec-labs-eng/aztec-node/blob/d2e67c1d938f06a6476dd7d4bd01e73771923dd1/Makefile).

Useful commands after the initial build:

| Command | Working directory | Purpose |
| --- | --- | --- |
| `make fast` | Checkout root | Broader development build; also collects test commands. |
| `./bootstrap.sh` | `yarn-project/` | Regenerate inputs and rebuild TypeScript. |
| `yarn build:dev` | `yarn-project/` | Recompile TypeScript as files change. |
| `yarn test` | `yarn-project/<package>/` | Run a package's tests after building. |

Run `./bootstrap.sh` from inside `yarn-project/` when toolchain pins or generated
inputs change: `yarn build` only recompiles TypeScript. Make targets ending in `-tests`
collect test commands rather than executing them. End-to-end tests need Foundry's
`anvil`; consult the
[TypeScript development guide](https://github.com/aztec-labs-eng/aztec-node/blob/d2e67c1d938f06a6476dd7d4bd01e73771923dd1/yarn-project/CLAUDE.md)
and [package README](https://github.com/aztec-labs-eng/aztec-node/blob/d2e67c1d938f06a6476dd7d4bd01e73771923dd1/yarn-project/README.md)
for the relevant test setup.

## Working on bb-ref

From this repository's root, build the native Rust binary in the same shell:

```sh
./build-bb-ref.sh
```

This runs `cargo build --release --locked --features bb-avm` in `bb-ref/`, producing
`bb-ref/target/release/bb-ref` and `bb-ref/target/release/bb-ref-compat`.
Extra arguments are forwarded to Cargo. The node's toolchain bootstrap also
builds them automatically. The build initializes bb-ref's pinned aztec-packages
submodule and builds its `libbb-avm-sim.a` with Zig 0.15.1.
Nix supplies the libc++ runtime used to link it. The library build skips
the C++ `bb` executable and respects the shell's build concurrency.
From an interactive `./dev.sh` shell, both checkouts are available:

```sh
make yarn-project
cd ../bb-ref
cargo build --release --locked --features bb-avm
```

The checkout is pinned at
[`3009f0d4876e`](https://github.com/charlielye/bb-ref/commit/3009f0d4876e7cfe74884b768064f4dd478ad0bb),
which includes AVM proving support and retains the v6 oracle pin. Rust 1.91.0 supports its use of
[`u64::carrying_add`](https://doc.rust-lang.org/std/primitive.u64.html#method.carrying_add).
The AVM feature needs the pinned C++ simulation/trace-generation library, not a
separate C++ prover process. Proving needs Barretenberg's CRS cache in `~/.bb-crs`
(or `CRS_PATH`). bb-ref loads it on demand; `bb-ref/tools/fetch_crs.sh` downloads
the CRS for its default tests. Larger rollups need at least 2^23 + 2 BN254 points.

The patched `bb-ref-compat` binary serves the released v6 bb.js protocol over Unix
sockets, stdin, or replay files. It translates the command/response tags and
initializes the handler without warmup; payload bytes are preserved. Unlike the
original CLI's oracle protocol, it accepts the released v6 client's framing and
SRS commands; both load CRS on demand.
The shell sets `BB_BINARY_PATH` to `scripts/bb`, which selects this adapter for
`msgpack run` and the original Rust binary for `prove`, `verify`, and `write_vk`.
AVM requests are passed to bb-ref's actual handlers. The node's separate
`@aztec-foundation/bb-avm-sim` service remains the published C++ simulator.

Run the integration checks from this repository's root:

```sh
./test-bb-ref.sh
```

This builds Rust, installs the published v6 client packages under `.state/`,
downloads the test CRS under `.state/` (or uses `CRS_PATH`), and checks hashing
against v6 Wasm, oracle-proof verification and tamper rejection,
AVM proving/checking/verification, and pipe/socket framing.
These checks do not establish that the node works. `make yarn-project` currently
stops at the first contract's `bb aztec_process` call. Even with prebuilt contract
artifacts, `ChonkBatchVerifierStart` and `ChonkVerifyFromFields` remain unsupported
by bb-ref. The published bb.js Wasm implementation and other
foundation packages remain v6; this switches the native tools, and is not a
replacement for every C++ component in the node.

The v6 client targets [Barretenberg v6.0.0](https://github.com/AztecProtocol/barretenberg/releases/tag/v6.0.0),
built from aztec-packages
[`0219f11d8133`](https://github.com/AztecProtocol/aztec-packages/commit/0219f11d8133970df3974fe5ae65e006bf8c193a).
bb-ref's oracle pin is
[`11176834a1ec`](https://github.com/AztecProtocol/aztec-packages/commit/11176834a1ecb6b6b882f8d1dcc1b40b33dfeab3),
based on `next` at `2be71b2f5d`. Its Honk, Chonk, circuit builder and relation sources
match the release after removing comments and whitespace; the pin adds a test dumper.
This identifies the matching proving protocol. The transport adapter handles
the oracle's `Init`, prefixed names, and different message framing; it does not
add missing prover or simulator operations.

## Toolchain requirements

The pinned upstream
[`bootstrap.sh`](https://github.com/aztec-labs-eng/aztec-node/blob/d2e67c1d938f06a6476dd7d4bd01e73771923dd1/bootstrap.sh)
expects:

| Tool | Version |
| --- | --- |
| Node.js | At least 24.12.0 |
| Yarn via Corepack | 4.13.0 |
| Clang | At least 20.0.0 |
| CMake | At least 3.24 |
| Zig | At least 0.15.1 |
| Rust via rustup | 1.89.0 |
| WASI SDK | 27.0 |
| Foundry (`forge`, `anvil`) | 1.8.5 |

The dependency check also probes Git, curl, `awk`, `jq`, GNU Parallel, zstd,
Corepack, solhint, yq v4, and, on Linux, `ldid`. The shell supplies these tools,
including the versioned `clang++-20` command. The WASI SDK path is provided by
the shell and supported by the patch series. On macOS, the shell uses the system
`nc`; Linux shells include `netcat-openbsd`.

Noir binaries and the native bb-ref links are provisioned by the patched
[`labs-aztec-toolchain`](https://github.com/aztec-labs-eng/aztec-node/blob/d2e67c1d938f06a6476dd7d4bd01e73771923dd1/labs-aztec-toolchain/README.md).
Keep its pinned `nargo` rather than substituting a globally installed version.
Foundation TypeScript/Wasm packages remain published v6 packages. Builds still
need network access to obtain upstream artifacts.

## Upstream references

- [Development container](https://github.com/aztec-labs-eng/aztec-node/blob/main/build-images/README.md)
- [CI overview](https://github.com/aztec-labs-eng/aztec-node/blob/main/CI.md)
- [Contribution guidelines](https://github.com/aztec-labs-eng/aztec-node/blob/main/CONTRIBUTING.md)

# aztec-node-devenv

A Nix development shell for [aztec-node](https://github.com/aztec-labs-eng/aztec-node/)
and [bb-ref](https://github.com/charlielye/bb-ref).

## Getting started

On Ubuntu or macOS (Apple Silicon) with
[Nix](https://nixos.org/download/) installed:

```sh
./dev.sh
./bootstrap.sh
```

`dev.sh` clones `aztec-node/` and `bb-ref/` if they are missing, checks the revisions
in `aztec-node.rev` and `bb-ref.rev`, applies `patches/series` to the node,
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
Yarn, npm packages, Noir and Barretenberg releases, and build artifacts.

Build concurrency defaults to two jobs. Override `MAKE_JOBS`, `PARALLELISM`,
`RAYON_NUM_THREADS`, or `HARDWARE_CONCURRENCY` for larger machines. Docker image
builds and container-based tests need a working Docker daemon.
Browser downloads are skipped during dependency installation; browser tests
also need `yarn playwright install` and Playwright's Ubuntu runtime libraries.

Upstream code changes are kept as ordered patch files in `patches/`. The WASI
patch lets upstream use `WASI_SDK_PATH` instead of requiring a privileged
installation under `/opt`.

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

This runs `cargo build --release --locked` in `bb-ref/`, producing
`bb-ref/target/release/bb-ref`. Extra arguments are forwarded to Cargo.
From an interactive `./dev.sh` shell, both checkouts are available:

```sh
make yarn-project
cd ../bb-ref
cargo build --release --locked
```

The checkout is pinned at
[`be429373900e`](https://github.com/charlielye/bb-ref/commit/be429373900e8bc5237e343b61d494ad170db8e6),
which first ported the v6 security batch. Rust 1.91.0 supports its use of
[`u64::carrying_add`](https://doc.rust-lang.org/std/primitive.u64.html#method.carrying_add).
It needs no Barretenberg checkout or differential fixtures.
Running `bb-ref msgpack run --input -` also needs Barretenberg's CRS cache in
`~/.bb-crs` (or `CRS_PATH`): `bn254_g1.dat` with at least 2^23 + 2 points and
`grumpkin_g1_v2.flat.dat` with at least 2^16 points. This revision preloads them
at server startup, even with empty input.

The node uses [Barretenberg v6.0.0](https://github.com/AztecProtocol/barretenberg/releases/tag/v6.0.0),
built from aztec-packages
[`0219f11d8133`](https://github.com/AztecProtocol/aztec-packages/commit/0219f11d8133970df3974fe5ae65e006bf8c193a).
bb-ref's oracle pin is
[`11176834a1ec`](https://github.com/AztecProtocol/aztec-packages/commit/11176834a1ecb6b6b882f8d1dcc1b40b33dfeab3),
based on `next` at `2be71b2f5d`. Its Honk, Chonk, circuit builder and relation sources
match the release after removing comments and whitespace; the pin adds a test dumper.
This identifies the matching proving protocol, not a released bb-ref version or
a drop-in node prover: the oracle also carries the bb.js API patch, including
`Init` and different message framing. Node integration needs separate validation.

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

Noir and Barretenberg binaries are provisioned separately by
[`labs-aztec-toolchain`](https://github.com/aztec-labs-eng/aztec-node/blob/d2e67c1d938f06a6476dd7d4bd01e73771923dd1/labs-aztec-toolchain/README.md).
Keep its pinned `nargo` rather than substituting a globally installed version.
Barretenberg is consumed as prebuilt tools and published packages in this repo.
Builds therefore still need network access to obtain upstream artifacts.

## Upstream references

- [Development container](https://github.com/aztec-labs-eng/aztec-node/blob/main/build-images/README.md)
- [CI overview](https://github.com/aztec-labs-eng/aztec-node/blob/main/CI.md)
- [Contribution guidelines](https://github.com/aztec-labs-eng/aztec-node/blob/main/CONTRIBUTING.md)

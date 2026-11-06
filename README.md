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
SDK 34.0, using native binaries for each platform. The locked `rust-overlay` input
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
The checksum patch records the unchanged SQLite hashes in the GNU sort order
produced by upstream's vendoring script on Ubuntu.

Upstream was reviewed at
[`5637cd88ce90`](https://github.com/aztec-labs-eng/aztec-node/tree/5637cd88ce9044d41d431f7bfd6d2d835f0d9b16)
on 2026-11-06. Requirements may change with the upstream revision.

## Working on aztec-node

The main development areas are `yarn-project/` (the TypeScript node, client SDK,
PXE, sequencer, and prover) and `noir-projects/` (Noir contract libraries).

The entrypoint prepares the checkout and its dependencies. Inside its shell:

```sh
./bootstrap.sh check
make yarn-project
```

`init` brings submodules, including the required `ci3/` scripts, to their pinned
commits. Run it in new worktrees too. `check` verifies dependencies; it does not
install them. `make yarn-project` builds the TypeScript packages and their Noir
and toolchain prerequisites. See the upstream
[build targets](https://github.com/aztec-labs-eng/aztec-node/blob/5637cd88ce9044d41d431f7bfd6d2d835f0d9b16/Makefile).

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
[TypeScript development guide](https://github.com/aztec-labs-eng/aztec-node/blob/5637cd88ce9044d41d431f7bfd6d2d835f0d9b16/yarn-project/CLAUDE.md)
and [package README](https://github.com/aztec-labs-eng/aztec-node/blob/5637cd88ce9044d41d431f7bfd6d2d835f0d9b16/yarn-project/README.md)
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
./target/release/bb-ref msgpack run --input - < /dev/null
```

The checkout is pinned at
[`c505197312c7`](https://github.com/charlielye/bb-ref/tree/c505197312c7a3fd8a0e830827112a4a8c8f527b).
Its default native build compiles the `ipc-runtime` dependency with the shell's
Clang C++20 compiler. Rust 1.91.0 is required for its use of
[`u64::carrying_add`](https://doc.rust-lang.org/std/primitive.u64.html#method.carrying_add).
It needs no Barretenberg checkout or differential fixtures.
The optional `bb-avm` feature additionally requires bb-ref's pinned C++ AVM
simulation library; see its [build instructions](https://github.com/charlielye/bb-ref/blob/c505197312c7a3fd8a0e830827112a4a8c8f527b/pin/build.sh).

The node still uses its pinned Barretenberg release (`6.0.0-rc.7`). Building
bb-ref alongside it is preparation for integrating a replacement prover; bb-ref's
protocol pin is independent of the node's, so compatibility needs separate validation.

## Toolchain requirements

The pinned upstream
[`bootstrap.sh`](https://github.com/aztec-labs-eng/aztec-node/blob/5637cd88ce9044d41d431f7bfd6d2d835f0d9b16/bootstrap.sh)
expects:

| Tool | Version |
| --- | --- |
| Node.js | At least 26.12.0 |
| Yarn via Corepack | 4.13.0 |
| Clang | At least 20.0.0 |
| CMake | At least 3.24 |
| Zig | At least 0.15.1 |
| Rust via rustup | 1.89.0 |
| WASI SDK | 34.0 |
| Foundry (`forge`, `anvil`) | 1.8.5 |

The dependency check also probes Git, curl, `awk`, `jq`, GNU Parallel, zstd,
Corepack, solhint, yq v4, and, on Linux, `ldid`. The shell supplies these tools,
including the versioned `clang++-20` command. The WASI SDK path is provided by
the shell and supported by the patch series. On macOS, the shell uses the system
`nc`; Linux shells include `netcat-openbsd`.

Noir and Barretenberg binaries are provisioned separately by
[`labs-aztec-toolchain`](https://github.com/aztec-labs-eng/aztec-node/blob/5637cd88ce9044d41d431f7bfd6d2d835f0d9b16/labs-aztec-toolchain/README.md).
Keep its pinned `nargo` rather than substituting a globally installed version.
Barretenberg is consumed as prebuilt tools and published packages in this repo.
Builds therefore still need network access to obtain upstream artifacts.

## Upstream references

- [Development container](https://github.com/aztec-labs-eng/aztec-node/blob/main/build-images/README.md)
- [CI overview](https://github.com/aztec-labs-eng/aztec-node/blob/main/CI.md)
- [Contribution guidelines](https://github.com/aztec-labs-eng/aztec-node/blob/main/CONTRIBUTING.md)

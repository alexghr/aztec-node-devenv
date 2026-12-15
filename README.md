# aztec-node-devenv

A [`devenv`](https://devenv.sh/) environment for developing the public
[aztec-node](https://github.com/aztec-labs-eng/aztec-node) inside
[Pact](https://forge.alexghr.me/ag/pact) containers.

## Usage in Pact

Pact bundles `nix` and `devenv` in its container toolset. Clone this repository
alongside your `aztec-node` checkout in `/home/pact/workspace`:

```sh
git clone ssh://forgejo@forge.alexghr.me/ag/aztec-node-devenv
git clone https://github.com/aztec-labs-eng/aztec-node
```

Run commands from inside your `aztec-node` checkout with `./shell`:

```sh
cd aztec-node
../aztec-node-devenv/shell ./bootstrap.sh init
../aztec-node-devenv/shell make yarn-project
../aztec-node-devenv/shell                # interactive shell in aztec-node/
```

`./shell` activates `aztec-node-devenv` from this repository, preserves your
working directory, and keeps `.devenv/` (including cached Rustup, Cargo, and
Corepack state) inside `aztec-node-devenv/` so `aztec-node`'s working tree stays
clean.

Standard `devenv` entrypoints also work directly from `aztec-node-devenv/`:

```sh
devenv shell
devenv shell -- node --version
devenv test
```

(`devenv --from path:/home/pact/workspace/aztec-node-devenv` also works from
another directory, but writes `.devenv/` and `devenv.lock` into the current
directory; use `./shell` from an `aztec-node` checkout to keep its working tree
clean.)

## Working on aztec-node

Common commands from an `aztec-node` checkout (prefix with `../aztec-node-devenv/shell`
or run inside an interactive shell):

| Command | Working directory | Purpose |
| --- | --- | --- |
| `./bootstrap.sh init` | `aztec-node/` | Initialize `ci3/` submodule (also required in new worktrees). |
| `make labs-aztec-toolchain` | `aztec-node/` | Provision pinned `nargo`, `bb`, and `bb-avm` binaries. |
| `make yarn-project` | `aztec-node/` | Build Noir prerequisites and the TypeScript monorepo. |
| `make spartan` | `aztec-node/` | Lint Helm charts and validate Terraform formatting. |
| `./bootstrap.sh` | `aztec-node/yarn-project/` | Regenerate generated inputs and rebuild TypeScript. |
| `yarn build` | `aztec-node/yarn-project/` | Recompile TypeScript without code generation. |
| `yarn workspace @aztec-labs/<pkg> test` | `aztec-node/yarn-project/` | Run package tests. |
| `yarn format` / `yarn lint` | `aztec-node/yarn-project/` | Format or lint TypeScript packages. |

Build concurrency defaults to `MAKE_JOBS=2` and `NODE_OPTIONS="--max-old-space-size=8192"`
to avoid OOMs in shared containers. Override via the caller environment, for
example:

```sh
MAKE_JOBS=8 ../aztec-node-devenv/shell make yarn-project
```

## Pact container notes

- **Root `./bootstrap.sh check` and `/opt/wasi-sdk`:** Upstream `aztec-node`'s
  root `bootstrap.sh` checks `/opt/wasi-sdk/VERSION`, which cannot be created by
  the non-root Pact user. This environment supplies WASI SDK 34.0 via
  `WASI_SDK_PATH`. Run `make yarn-project`, `make noir-projects`, `make spartan`,
  or component `./bootstrap.sh` scripts directly—none of them read `/opt/wasi-sdk`.
- **Docker / DinD:** Pact provides `docker` on `PATH` even without `--dind`.
  Targets that build images or require a Docker daemon (`release-image`,
  `aztec-up`, container-isolated tests) need a Pact session started with `--dind`.
  Without `--dind`, `ci3` falls back to `CI_REDIS_AVAILABLE=0` (export
  `CI_REDIS_AVAILABLE=0` to silence the fallback warning).
- **State persistence:** `RUSTUP_HOME`, `CARGO_HOME`, and `COREPACK_HOME` live
  under `.devenv/state/` and persist across Pact stop/resume when this repository
  sits in `/home/pact/workspace`. Upstream caches under `$HOME` (such as `~/.svm`
  and `~/.bb-crs`) reside on container overlay storage and are repopulated on
  fresh containers.
- **Playwright browsers:** `PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1` is set by
  default; override it to `0` if running browser tests.
- **Noir & Barretenberg:** `labs-aztec-toolchain/bootstrap.sh` provisions pinned
  `nargo`, `bb`, and `bb-avm` releases into `aztec-node/labs-aztec-toolchain/bin/`.
  Network access is required for initial downloads, Yarn/Cargo dependencies, and
  `solc` warming via Foundry.

## Toolchain

Matches upstream `aztec-node` (`main` and `v6`, reviewed 2026-12-15):

| Tool | Version |
| --- | --- |
| Node.js | 26.x (>= 26.12.0) |
| Yarn (via Corepack on Node 26) | 4.13.0 |
| Clang (`clang-20`, `clang++-20`, `clang-format-20`) | 20.x |
| CMake | >= 3.24 |
| Zig | 0.15.x (>= 0.15.1) |
| Rust (via `rustup`, Nix-linked, `rustfmt`, `clippy`, Wasm targets) | 1.89.0 |
| WASI SDK (`WASI_SDK_PATH`) | 34.0 |
| Foundry (`forge`, `anvil`, `cast`, `chisel`) | 1.8.5 |
| `solhint` | 6.0.1 |
| `yq` | v4 |

Also includes `ninja`, `pkg-config`, `gnumake`, `python3`, `perl`, `doxygen`,
`jq`, `parallel`, `zstd`, `xxd`, `lsof`, `rsync`, `redis`, `openssl`, `zlib`,
`awscli2`, `kubectl`, `kind`, `kubernetes-helm`, `terraform`,
`google-cloud-sdk` (with `gke-gcloud-auth-plugin`), and on Linux `ldid` and
`netcat-openbsd`.

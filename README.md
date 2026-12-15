# aztec-node-devenv

A [`devenv`](https://devenv.sh/) environment for developing the public
[aztec-node](https://github.com/aztec-labs-eng/aztec-node) inside
[Pact](https://forge.alexghr.me/ag/pact) containers.

## Quick start in Pact

```sh
cd /home/pact/workspace
git clone ssh://forgejo@forge.alexghr.me/ag/aztec-node-devenv
cd aztec-node-devenv
./aztec setup
```

`setup` clones `../aztec-node` if missing, initializes `ci3` and runs
`make yarn-project`. It doesn't pull or switch branches in an existing checkout.
On a warm workspace, start with `./aztec doctor` instead. It checks for missing
artifacts, not whether they match your current sources.

```sh
./aztec build --ts       # TypeScript edits only
./aztec build --generate # Regenerate inputs and rebuild TypeScript
./aztec build            # Noir or toolchain changes: rebuild the full chain
./aztec test foundation src/array/sorted_array.test.ts
./aztec e2e src/automine/token/access_control.parallel.test.ts -t 'Manages admin'
```

Run `../aztec-node-devenv/aztec` from `aztec-node/` to use the same commands.
The wrapper prefers the current `aztec-node` worktree, then the sibling checkout.
`AZTEC_NODE_DIR` overrides both. Run `setup` once per new worktree. Use checkout
paths without spaces; the upstream Makefile requires this.

Builds and tests print a summary and a private log path in `.devenv/logs/`.
Search that file for details, or use `./aztec --verbose …` to stream output
instead. Test arguments are passed through; E2E runs serially. Check the counts:
some upstream packages exit successfully even when no tests match.

## Using upstream commands directly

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

## Local build logs without Docker

After `./bootstrap.sh init`, start the optional dashboard from the sibling
`aztec-node-devenv/` checkout. Leave ports 6379 and 4273 free and unset
`CI_REDIS_AVAILABLE` so `ci3` can detect Redis.

```sh
cd aztec-node-devenv
# Optional: export DASHBOARD_PASSWORD before starting the dashboard.
devenv --profile dashboard up -d
cd ../aztec-node
../aztec-node-devenv/shell make yarn-project
```

Open the `http://localhost:4273/<id>` links printed by the build. Sign in as
`aztec` with password `dev` unless overridden. Both services bind to loopback;
if working inside Pact, forward port 4273 to view the logs from the host.
Start a fresh shell after starting or stopping the dashboard. An explicit
`DASHBOARD_URL` takes precedence.

Run `devenv --profile dashboard down` in `aztec-node-devenv/` to stop both
services and discard the in-memory logs and test cache.

## Pact container notes

- **Root bootstrap:** On revisions that still check `/opt/wasi-sdk/VERSION`,
  use `make yarn-project` directly. This build does not require the WASI SDK.
- **Docker / DinD:** Pact provides `docker` on `PATH` even without `--dind`.
  Targets that build images or require a Docker daemon (`release-image`,
  `aztec-up`, container-isolated tests) need a Pact session started with `--dind`.
  Without Docker or a running Redis server, `ci3` disables log storage and test
  caching.
- **State persistence:** `RUSTUP_HOME`, `CARGO_HOME`, and `COREPACK_HOME` live
  under `.devenv/state/` and persist across Pact stop/resume when this repository
  sits in `/home/pact/workspace`. Upstream caches under `$HOME` (such as `~/.svm`
  and `~/.bb-crs`) reside on container overlay storage and are repopulated on
  fresh containers.
- **Browser downloads:** The shell defaults `PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD`
  and `PUPPETEER_SKIP_DOWNLOAD` to `1`. Set the relevant variable to `0` before
  installing dependencies if you need that browser.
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
| Foundry (`forge`, `anvil`, `cast`, `chisel`) | 1.8.5 |
| `solhint` | 6.0.1 |
| `yq` | v4 |

Also includes `ninja`, `pkg-config`, `gnumake`, `python3`, `perl`, `doxygen`,
`jq`, `parallel`, `zstd`, `xxd`, `lsof`, `rsync`, `redis`, `openssl`, `zlib`,
`awscli2`, `kubectl`, `kind`, `kubernetes-helm`, `terraform`,
`google-cloud-sdk` (with `gke-gcloud-auth-plugin`), and on Linux `ldid` and
`netcat-openbsd`.

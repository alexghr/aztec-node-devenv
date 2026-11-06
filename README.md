# aztec-node-devenv

A Nix development shell for [aztec-node](https://github.com/aztec-labs-eng/aztec-node/).

## Status

The Nix/devenv configuration is still to be added. The notes below describe the
upstream workflow and requirements the shell will need to support.

Upstream was reviewed at
[`5637cd88ce90`](https://github.com/aztec-labs-eng/aztec-node/tree/5637cd88ce9044d41d431f7bfd6d2d835f0d9b16)
on 2026-11-06. Requirements may change with the upstream revision.

## Working on aztec-node

The main development areas are `yarn-project/` (the TypeScript node, client SDK,
PXE, sequencer, and prover) and `noir-projects/` (Noir contract libraries).

With the upstream dependencies available, prepare a separate checkout:

```sh
git clone https://github.com/aztec-labs-eng/aztec-node.git
cd aztec-node
./bootstrap.sh init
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

## Toolchain requirements

The reviewed upstream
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
Corepack, solhint, yq v4, and, on Linux, `ldid`. Nix integration will need to
account for the versioned `clang++-20` command and the hard-coded
`/opt/wasi-sdk/VERSION` check.

Noir and Barretenberg binaries are provisioned separately by
[`labs-aztec-toolchain`](https://github.com/aztec-labs-eng/aztec-node/blob/5637cd88ce9044d41d431f7bfd6d2d835f0d9b16/labs-aztec-toolchain/README.md).
Keep its pinned `nargo` rather than substituting a globally installed version.
Barretenberg is consumed as prebuilt tools and published packages in this repo.
Builds therefore still need network access to obtain upstream artifacts.

## Upstream references

- [Development container](https://github.com/aztec-labs-eng/aztec-node/blob/main/build-images/README.md)
- [CI overview](https://github.com/aztec-labs-eng/aztec-node/blob/main/CI.md)
- [Contribution guidelines](https://github.com/aztec-labs-eng/aztec-node/blob/main/CONTRIBUTING.md)

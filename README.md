# aztec-node-devenv

Build and test [aztec-node](https://github.com/aztec-labs-eng/aztec-node) in
[Pact](https://forge.alexghr.me/ag/pact) with `./aztec`. No shell activation or
Docker daemon is needed for the examples below.

## First run

```sh
cd /home/pact/workspace
git clone https://forge.alexghr.me/ag/aztec-node-devenv.git
cd aztec-node-devenv
./aztec setup
```

`setup` clones `../aztec-node` if missing, initializes `ci3`, then runs
`make yarn-project`. It needs network access and a path without spaces. It
won't pull or switch branches in an existing checkout.

**Returning to a workspace?** Run `./aztec doctor` instead. It checks for
missing artifacts, not stale ones. Choose a rebuild based on what changed.

## Build and test

Run these from `aztec-node-devenv/`. Use `../aztec-node-devenv/aztec` from
`aztec-node/` instead if you prefer to work in the node checkout.

| What changed? | Command | Upstream build |
| --- | --- | --- |
| TypeScript only | `./aztec build --ts` | `yarn build` in `yarn-project/` |
| Inputs to code generation | `./aztec build --generate` | `./bootstrap.sh` in `yarn-project/` |
| Noir contracts or toolchain pins | `./aztec build` | `make yarn-project` at the repo root |

```sh
./aztec test foundation src/array/sorted_array.test.ts
./aztec e2e src/automine/token/access_control.parallel.test.ts -t 'Manages admin'
```

Test arguments pass through to the package runner. E2E tests run serially.
Check the test count: some packages exit successfully with no matches.

- **Worktrees:** Run `setup` once per worktree. Selection order: `AZTEC_NODE_DIR`,
  current `aztec-node` worktree, then the sibling `../aztec-node`. `doctor`
  shows the selected path and commit.
- **Logs:** Builds and tests print a summary and the path to the captured output
  in `.devenv/logs/`. Search that file on failure. `./aztec --verbose build`
  streams output instead of saving a wrapper log.
- **Other commands:** From `aztec-node/`, use `../aztec-node-devenv/shell make spartan`
  or `../aztec-node-devenv/shell` for an interactive shell. Both preserve your
  working directory and keep devenv state outside the node checkout.

## Optional local CI dashboard

The dashboard runs the code in `../aztec-node/ci3/dashboard`, even when using
another worktree. Initialize that sibling checkout first. Leave ports 6379 and
4273 free and unset `CI_REDIS_AVAILABLE` and `DASHBOARD_URL` for local discovery.

```sh
# From aztec-node-devenv/
devenv --profile dashboard up -d
./aztec --verbose build
```

Open a printed `http://localhost:4273/<id>` link. Sign in as `aztec` with
password `dev`, or set `DASHBOARD_PASSWORD` before startup. Both services bind
to loopback; forward port 4273 to view logs from the host.

`devenv --profile dashboard down` stops both services and clears Redis logs
and test cache. It leaves `.devenv/logs/` intact.

## Environment defaults

- `MAKE_JOBS=2` and `NODE_OPTIONS=--max-old-space-size=8192`. Override before
  the command, e.g. `MAKE_JOBS=4 ./aztec build`.
- Browser downloads are skipped. Set `PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=0` or
  `PUPPETEER_SKIP_DOWNLOAD=0` before installing dependencies if needed.
- Image builds and container-isolated tests require Pact `--dind`.
- See [devenv.nix](devenv.nix) for tools and version pins. Run `devenv test`
  to check the environment, not the node itself.

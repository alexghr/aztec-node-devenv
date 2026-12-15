{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform)
    system
    isLinux
    isDarwin
    isx86_64
    ;

  rustBin = inputs.rust-overlay.lib.mkRustBin { } pkgs;
  nodeRust = rustBin.stable."1.89.0".minimal.override {
    extensions = [
      "rustfmt"
      "clippy"
    ];
    targets = [
      "wasm32-unknown-unknown"
      "wasm32-wasip1"
    ];
  };

  dashboardPython = pkgs.python3.withPackages (ps: [
    ps.ansi2html
    ps.boto3
    ps.flask
    ps.flask-compress
    ps.flask-httpauth
    ps.gunicorn
    ps.redis
    ps.requests
  ]);

  nodejs = pkgs.nodejs_26;

  # Keep Yarn and native install scripts on the shell's Node version.
  corepack =
    pkgs.runCommand "corepack-node-${nodejs.version}"
      {
        nativeBuildInputs = [ pkgs.makeWrapper ];
      }
      ''
        mkdir -p $out/bin
        for command in corepack pnpm pnpx yarn; do
          makeWrapper ${nodejs}/bin/node $out/bin/$command \
            --add-flags ${pkgs.corepack}/bin/$command
        done
      '';

  arch = if isx86_64 then "amd64" else "arm64";
  foundryOs = if isDarwin then "darwin" else "linux";

  foundry = pkgs.stdenv.mkDerivation {
    pname = "foundry-bin";
    version = "1.8.5";
    src = pkgs.fetchurl {
      url = "https://github.com/foundry-rs/foundry/releases/download/v1.8.5/foundry_v1.8.5_${foundryOs}_${arch}.tar.gz";
      sha256 =
        {
          x86_64-linux = "6c66ffcc55fa4249197721baa3098bc208014ea1d8aa04b2ed50ac6bccffb226";
          aarch64-linux = "5bdce3dade8b6f0a65d4fccf6908426aee4905a988b08dce79d0a72fe7498310";
          aarch64-darwin = "56049728e25e44a61c7f2e49438023b0890cb45850ffcb7c882f90cd998baf83";
        }
        .${system};
    };
    nativeBuildInputs = lib.optionals isLinux [ pkgs.autoPatchelfHook ];
    buildInputs = [
      pkgs.openssl
      pkgs.libusb1
    ]
    ++ lib.optionals isLinux [ pkgs.stdenv.cc.cc.lib ];
    dontUnpack = true;
    installPhase = ''
      mkdir -p $out/bin
      tar xzf $src -C $out/bin
    '';
  };

  clangNames =
    pkgs.runCommand "clang-20-command-names"
      {
        nativeBuildInputs = [ pkgs.makeWrapper ];
      }
      ''
        mkdir -p $out/bin
        ln -s ${pkgs.llvmPackages_20.clang}/bin/clang $out/bin/clang-20
        ln -s ${pkgs.llvmPackages_20.clang}/bin/clang++ $out/bin/clang++-20
        makeWrapper ${pkgs.llvmPackages_20.clang-tools}/bin/clang-format $out/bin/clang-format-20
      '';

  solhint = pkgs.buildNpmPackage {
    pname = "solhint";
    version = "6.0.1";
    src = ./nix/solhint;
    inherit nodejs;
    npmDeps = pkgs.importNpmLock { npmRoot = ./nix/solhint; };
    npmConfigHook = pkgs.importNpmLock.npmConfigHook;
    nativeBuildInputs = [ pkgs.makeWrapper ];
    dontNpmBuild = true;
    installPhase = ''
      mkdir -p $out/lib/node_modules $out/bin
      cp -r node_modules/. $out/lib/node_modules/
      makeWrapper ${nodejs}/bin/node $out/bin/solhint \
        --add-flags $out/lib/node_modules/solhint/solhint.js
    '';
  };
in
{
  packages =
    with pkgs;
    [
      nodejs
      corepack
      solhint
      rustup
      zig_0_15
      llvmPackages_20.clang
      llvmPackages_20.lld
      clangNames
      cmake
      ninja
      pkg-config
      gnumake
      python3
      perl
      doxygen
      git
      curl
      wget
      jq
      yq-go
      parallel
      zstd
      xz
      unzip
      zip
      gawk
      gnused
      gnugrep
      coreutils
      findutils
      diffutils
      patch
      bash
      util-linux
      which
      file
      xxd
      lsof
      rsync
      time
      openssl
      openssl.dev
      zlib
      zlib.dev
      redis
      awscli2
      kubectl
      kind
      kubernetes-helm
      terraform
      (google-cloud-sdk.withExtraComponents [
        google-cloud-sdk.components.gke-gcloud-auth-plugin
      ])
      foundry
    ]
    ++ lib.optionals isLinux [
      ldid
      netcat-openbsd
      stdenv.cc.cc.lib
    ];

  env = {
    AZTEC_NODE_RUST_TOOLCHAIN = "${nodeRust}";
    RUSTUP_HOME = "${config.devenv.state}/rustup";
    CARGO_HOME = "${config.devenv.state}/cargo";
    COREPACK_HOME = "${config.devenv.state}/corepack";
    RUSTUP_TOOLCHAIN = "aztec-node-1.89.0";
    RUSTUP_AUTO_INSTALL = "0";
    COREPACK_ENABLE_DOWNLOAD_PROMPT = "0";
    CC = "clang-20";
    CXX = "clang++-20";
    PKG_CONFIG_PATH = lib.makeSearchPath "lib/pkgconfig" [
      pkgs.openssl.dev
      pkgs.zlib.dev
    ];
  };

  profiles.dashboard.module = {
    processes.redis = {
      exec = ''
        exec redis-server --bind 127.0.0.1 --save "" --appendonly no --dir "$DEVENV_RUNTIME"
      '';
      ready.exec = "redis-cli ping | grep -q PONG";
      ready.period = 1;
    };
    processes.dashboard = {
      after = [ "devenv:processes:redis" ];
      exec = ''
        cd "$DEVENV_ROOT/../aztec-node/ci3/dashboard" || exit 1
        export REDIS_HOST=127.0.0.1 REDIS_PORT=6379
        export DASHBOARD_PASSWORD="''${DASHBOARD_PASSWORD:-dev}"
        export AWS_EC2_METADATA_DISABLED=true PYTHONDONTWRITEBYTECODE=1
        exec ${dashboardPython}/bin/gunicorn --bind 127.0.0.1:4273 \
          --pid "$DEVENV_ROOT/.devenv/dashboard.pid" rk:app
      '';
      ready.exec = "nc -z 127.0.0.1 4273";
      ready.period = 1;
    };

    enterTest = lib.mkAfter ''
      key="dashboard-test-$$"
      printf 'local build log' | gzip | redis-cli -x SETEX "$key" 60 >/dev/null
      log=$(curl -fsS -u "aztec:''${DASHBOARD_PASSWORD:-dev}" "http://localhost:4273/$key.txt")
      [[ "$log" == 'local build log' ]]
    '';
  };

  enterShell = ''
    # ci3 detects native Redis but only discovers the dashboard via Docker.
    if [[ -z "''${DASHBOARD_URL:-}" && -f "$DEVENV_ROOT/.devenv/dashboard.pid" ]] &&
       kill -0 "$(<"$DEVENV_ROOT/.devenv/dashboard.pid")" 2>/dev/null; then
      export DASHBOARD_URL=http://localhost:4273
    fi

    export PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD="''${PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD:-1}"
    export PUPPETEER_SKIP_DOWNLOAD="''${PUPPETEER_SKIP_DOWNLOAD:-1}"
    export MAKE_JOBS="''${MAKE_JOBS:-2}"
    export CARGO_BUILD_JOBS="''${CARGO_BUILD_JOBS:-$MAKE_JOBS}"
    export CMAKE_BUILD_PARALLEL_LEVEL="''${CMAKE_BUILD_PARALLEL_LEVEL:-$MAKE_JOBS}"
    export PARALLELISM="''${PARALLELISM:-$MAKE_JOBS}"
    export RAYON_NUM_THREADS="''${RAYON_NUM_THREADS:-$MAKE_JOBS}"
    export HARDWARE_CONCURRENCY="''${HARDWARE_CONCURRENCY:-$MAKE_JOBS}"
    export PARALLEL="''${PARALLEL:---jobs $MAKE_JOBS}"
    export NODE_OPTIONS="''${NODE_OPTIONS:---max-old-space-size=8192}"

    mkdir -p "$RUSTUP_HOME" "$CARGO_HOME" "$COREPACK_HOME"
    if [[ "$(readlink "$RUSTUP_HOME/toolchains/aztec-node-1.89.0" 2>/dev/null || true)" != "$AZTEC_NODE_RUST_TOOLCHAIN" ]]; then
      rustup toolchain link aztec-node-1.89.0 "$AZTEC_NODE_RUST_TOOLCHAIN" >/dev/null
      rustup default aztec-node-1.89.0 >/dev/null
    fi
    export PATH="$PATH:$CARGO_HOME/bin"

    if [[ "$(ulimit -n)" != "unlimited" ]] && (( $(ulimit -n) < 65536 )); then
      ulimit -n 65536 2>/dev/null || true
    fi
  '';

  enterTest = ''
    set -euo pipefail

    min_version() {
      [[ "$(printf '%s\n' "$1" "$2" | sort -V | head -n1)" == "$1" ]]
    }

    for cmd in \
      node corepack yarn solhint rustup rustc cargo zig \
      clang-20 clang++-20 clang-format-20 cmake ninja make pkg-config \
      python3 perl doxygen git curl wget jq yq parallel zstd xz unzip zip \
      awk sed grep xxd lsof rsync redis-cli aws kubectl kind helm terraform \
      gcloud gke-gcloud-auth-plugin forge anvil cast openssl; do
      command -v "$cmd" >/dev/null || { echo "missing command: $cmd" >&2; exit 1; }
    done

    if [[ "$(uname -s)" == "Linux" ]]; then
      for cmd in ldid nc; do
        command -v "$cmd" >/dev/null || { echo "missing linux command: $cmd" >&2; exit 1; }
      done
    fi

    node_ver=$(node --version | sed 's/^v//')
    min_version 26.12.0 "$node_ver" || { echo "node too old: $node_ver" >&2; exit 1; }

    clang_ver=$(clang++-20 -dumpversion)
    min_version 20.0.0 "$clang_ver" || { echo "clang++-20 too old: $clang_ver" >&2; exit 1; }

    cmake_ver=$(cmake --version | head -n1 | awk '{print $3}')
    min_version 3.24 "$cmake_ver" || { echo "cmake too old: $cmake_ver" >&2; exit 1; }

    zig_ver=$(zig version)
    min_version 0.15.1 "$zig_ver" || { echo "zig too old: $zig_ver" >&2; exit 1; }

    yq --version | grep -q "version v4"
    rustup show | grep -q "1.89.0"
    rustc --version | grep -q "1.89.0"
    cargo fmt --version >/dev/null
    cargo clippy --version >/dev/null
    forge --version | grep -q "1.8.5"
    anvil --version | grep -q "1.8.5"
    cast --version | grep -q "1.8.5"
    corepack --version >/dev/null
    solhint --version >/dev/null
    pkg-config --exists openssl zlib

    tmpdir=$(mktemp -d)
    trap 'rm -rf "$tmpdir"' EXIT
    printf 'pub fn add(a: i32, b: i32) -> i32 { a + b }\n' > "$tmpdir/lib.rs"
    rustc --crate-type=lib --target=wasm32-unknown-unknown "$tmpdir/lib.rs" -o "$tmpdir/lib_unk.rlib"
    rustc --crate-type=lib --target=wasm32-wasip1 "$tmpdir/lib.rs" -o "$tmpdir/lib_wasi.rlib"
    printf '#include <iostream>\nint main() { std::cout << "ok\\n"; }\n' > "$tmpdir/main.cc"
    clang++-20 "$tmpdir/main.cc" -o "$tmpdir/main"
    [[ "$("$tmpdir/main")" == "ok" ]]

    # Exercise the wrapper without cloning or compiling aztec-node.
    export AZTEC_NODE_DIR="$tmpdir/node"
    mkdir -p "$AZTEC_NODE_DIR"/{ci3,yarn-project/aztec-node}
    touch "$AZTEC_NODE_DIR"/{ci3/source,yarn-project/aztec-node/package.json}
    touch "$AZTEC_NODE_DIR/bootstrap.sh"
    cat > "$AZTEC_NODE_DIR/yarn-project/bootstrap.sh" <<'EOF'
    #!/usr/bin/env bash
    echo 'Error: failed generation' >&2
    seq 1000
    exit 23
    EOF
    chmod +x "$AZTEC_NODE_DIR"/{,yarn-project/}bootstrap.sh
    status=0
    output=$("$DEVENV_ROOT/aztec" build --generate 2>&1) || status=$?
    [[ $status == 23 && "$output" == *'failed generation'* && "''${#output}" -lt 1000 ]]
    log=$(awk '/^Log: / { sub(/^Log: /, ""); print; exit }' <<< "$output")
    grep -qx 500 "$log"
    rm "$log"
  '';
}

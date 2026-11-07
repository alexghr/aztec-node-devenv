{
  description = "Linux and macOS development environment for aztec-node";

  inputs.nixpkgs.url = "https://releases.nixos.org/nixpkgs/nixpkgs-26.11pre1108556.6dadaf4375be/nixexprs.tar.zst";
  inputs.rust-overlay = {
    url = "github:oxalica/rust-overlay";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, rust-overlay, ... }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
      forSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      devShells = forSystems (system:
        let
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
            overlays = [ rust-overlay.overlays.default ];
          };
          inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin isx86_64;
          nodeRust = pkgs.rust-bin.stable."1.89.0".minimal.override {
            extensions = [ "rustfmt" ];
            targets = [ "wasm32-unknown-unknown" "wasm32-wasip1" ];
          };
          bbRefRust = pkgs.rust-bin.stable."1.91.0".minimal.override {
            extensions = [ "rustfmt" ];
          };
          nodejs = pkgs.nodejs_24;
          # Keep Yarn and native install scripts on the shell's Node version.
          corepack = pkgs.runCommand "corepack-node-${nodejs.version}" {
            nativeBuildInputs = [ pkgs.makeWrapper ];
          } ''
            mkdir -p $out/bin
            for command in corepack pnpm pnpx yarn; do
              makeWrapper ${nodejs}/bin/node $out/bin/$command \
                --add-flags ${pkgs.corepack}/bin/$command
            done
          '';
          arch = if isx86_64 then "amd64" else "arm64";
          wasiArch = if isx86_64 then "x86_64" else "arm64";
          foundryOs = if isDarwin then "darwin" else "linux";
          wasiOs = if isDarwin then "macos" else "linux";
          foundry = pkgs.stdenv.mkDerivation {
            pname = "foundry-bin";
            version = "1.8.5";
            src = pkgs.fetchurl {
              url = "https://github.com/foundry-rs/foundry/releases/download/v1.8.5/foundry_v1.8.5_${foundryOs}_${arch}.tar.gz";
              sha256 = {
                x86_64-linux = "6c66ffcc55fa4249197721baa3098bc208014ea1d8aa04b2ed50ac6bccffb226";
                aarch64-linux = "5bdce3dade8b6f0a65d4fccf6908426aee4905a988b08dce79d0a72fe7498310";
                aarch64-darwin = "56049728e25e44a61c7f2e49438023b0890cb45850ffcb7c882f90cd998baf83";
              }.${system};
            };
            nativeBuildInputs = pkgs.lib.optionals isLinux [ pkgs.autoPatchelfHook ];
            buildInputs = [ pkgs.openssl pkgs.libusb1 ]
              ++ pkgs.lib.optionals isLinux [ pkgs.stdenv.cc.cc.lib ];
            dontUnpack = true;
            installPhase = ''
              mkdir -p $out/bin
              tar xzf $src -C $out/bin
            '';
          };
          wasiSdk = pkgs.stdenv.mkDerivation {
            pname = "wasi-sdk";
            version = "27.0";
            src = pkgs.fetchurl {
              url = "https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-27/wasi-sdk-27.0-${wasiArch}-${wasiOs}.tar.gz";
              sha256 = {
                x86_64-linux = "b7d4d944c88503e4f21d84af07ac293e3440b1b6210bfd7fe78e0afd92c23bc2";
                aarch64-linux = "4cf4c553c4640e63e780442146f87d83fdff5737f988c06a6e3b2f0228e37665";
                aarch64-darwin = "055c3dc2766772c38e71a05d353e35c322c7b2c6458a36a26a836f9808a550f8";
              }.${system};
            };
            nativeBuildInputs = pkgs.lib.optionals isLinux [ pkgs.autoPatchelfHook ];
            buildInputs = [ pkgs.zlib pkgs.zstd pkgs.libxml2 pkgs.ncurses ]
              ++ pkgs.lib.optionals isLinux [ pkgs.stdenv.cc.cc.lib ];
            dontBuild = true;
            # These archives include cross-target objects that must stay unmodified.
            dontStrip = true;
            installPhase = ''
              mkdir -p $out
              cp -a . $out/
            '';
          };
          clangNames = pkgs.runCommand "clang-20-command-names" {
            nativeBuildInputs = [ pkgs.makeWrapper ];
          } ''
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
          default = pkgs.mkShell {
            packages = with pkgs; [
              nodejs corepack solhint rustup zig_0_15
              llvmPackages_20.clang llvmPackages_20.lld clangNames
              cmake ninja pkg-config gnumake python3 perl doxygen
              git curl wget jq yq-go parallel zstd xz unzip zip
              gawk gnused gnugrep coreutils findutils diffutils patch
              bash util-linux which file xxd lsof rsync
              redis awscli2 kubectl kind kubernetes-helm terraform
              (google-cloud-sdk.withExtraComponents [ google-cloud-sdk.components.gke-gcloud-auth-plugin ])
              foundry
            ] ++ pkgs.lib.optionals isLinux [ pkgs.ldid pkgs.netcat-openbsd ];
            buildInputs = with pkgs; [ openssl zlib llvmPackages_20.libcxx ]
              ++ pkgs.lib.optionals isLinux [ pkgs.stdenv.cc.cc.lib ];
            WASI_SDK_PATH = "${wasiSdk}";
            AZTEC_NODE_RUST_TOOLCHAIN = "${nodeRust}";
            BB_REF_RUST_TOOLCHAIN = "${bbRefRust}";
            BB_AVM_CXX_LIB_DIR = "${pkgs.lib.getLib pkgs.llvmPackages_20.libcxx}/lib";
            CC = "clang-20";
            CXX = "clang++-20";
            shellHook = ''
              source ${./scripts/prepare-shell.sh} || exit 1
            '';
          };
        });
    };
}

{
  description = "Ubuntu development environment for aztec-node";

  inputs.nixpkgs.url = "https://releases.nixos.org/nixpkgs/nixpkgs-26.11pre1108556.6dadaf4375be/nixexprs.tar.zst";

  outputs = { nixpkgs, ... }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      devShells = forSystems (system:
        let
          pkgs = import nixpkgs { inherit system; config.allowUnfree = true; };
          nodejs = pkgs.nodejs_26;
          # Nixpkgs' Corepack otherwise runs Yarn and native install scripts with Node 24.
          corepack = pkgs.runCommand "corepack-node-${nodejs.version}" {
            nativeBuildInputs = [ pkgs.makeWrapper ];
          } ''
            mkdir -p $out/bin
            for command in corepack pnpm pnpx yarn; do
              makeWrapper ${nodejs}/bin/node $out/bin/$command \
                --add-flags ${pkgs.corepack}/bin/$command
            done
          '';
          arch = if system == "x86_64-linux" then "amd64" else "arm64";
          wasiArch = if system == "x86_64-linux" then "x86_64" else "arm64";
          foundry = pkgs.stdenv.mkDerivation {
            pname = "foundry-bin";
            version = "1.8.5";
            src = pkgs.fetchurl {
              url = "https://github.com/foundry-rs/foundry/releases/download/v1.8.5/foundry_v1.8.5_linux_${arch}.tar.gz";
              sha256 = if system == "x86_64-linux"
                then "6c66ffcc55fa4249197721baa3098bc208014ea1d8aa04b2ed50ac6bccffb226"
                else "5bdce3dade8b6f0a65d4fccf6908426aee4905a988b08dce79d0a72fe7498310";
            };
            nativeBuildInputs = [ pkgs.autoPatchelfHook ];
            buildInputs = [ pkgs.stdenv.cc.cc.lib pkgs.openssl pkgs.libusb1 ];
            dontUnpack = true;
            installPhase = ''
              mkdir -p $out/bin
              tar xzf $src -C $out/bin
            '';
          };
          wasiSdk = pkgs.stdenv.mkDerivation {
            pname = "wasi-sdk";
            version = "34.0";
            src = pkgs.fetchurl {
              url = "https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-34/wasi-sdk-34.0-${wasiArch}-linux.tar.gz";
              sha256 = if system == "x86_64-linux"
                then "b761e3a0721dbae9c09a0059e5fdb2bf917d1b4a8a7b430fb3b5aafb0984b2c4"
                else "f7e243dff54d60bcc576e94d6166b69f410f2500ae4a9ceef34315be10e77971";
            };
            nativeBuildInputs = [ pkgs.autoPatchelfHook ];
            buildInputs = [ pkgs.stdenv.cc.cc.lib pkgs.zlib pkgs.zstd pkgs.libxml2 pkgs.ncurses ];
            dontBuild = true;
            # These archives include cross-target objects that must stay unmodified.
            dontStrip = true;
            installPhase = ''
              mkdir -p $out
              cp -a . $out/
            '';
          };
          clangNames = pkgs.runCommand "clang-20-command-names" {} ''
            mkdir -p $out/bin
            ln -s ${pkgs.llvmPackages_20.clang}/bin/clang $out/bin/clang-20
            ln -s ${pkgs.llvmPackages_20.clang}/bin/clang++ $out/bin/clang++-20
            ln -s ${pkgs.llvmPackages_20.clang-tools}/bin/clang-format $out/bin/clang-format-20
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
              bash util-linux which file xxd lsof netcat-openbsd rsync
              redis awscli2 kubectl kind kubernetes-helm terraform
              (google-cloud-sdk.withExtraComponents [ google-cloud-sdk.components.gke-gcloud-auth-plugin ])
              ldid foundry
            ];
            buildInputs = with pkgs; [ openssl zlib stdenv.cc.cc.lib ];
            WASI_SDK_PATH = "${wasiSdk}";
            CC = "clang-20";
            CXX = "clang++-20";
            shellHook = ''
              source ${./scripts/prepare-shell.sh} || exit 1
            '';
          };
        });
    };
}

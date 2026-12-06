{
  myLib,
  config,
  inputs,
  pkgs,
  lib,
  ...
}:
let
  inherit (inputs) crucible;
  inherit (pkgs.stdenv.hostPlatform) system;
  cargo-plugins = with pkgs; [
    cargo-edit # cargo add/rm/upgrade
    cargo-shear # find unused deps, workspace-aware
    cargo-expand # macro expansion
    cargo-deny # dependency linter
    cargo-nextest # test runner
    cargo-vet # supply-chain audits
    bacon # background checker
    cargo-generate # cargo, make me a project
  ];
in
myLib.mkHomeModule {
  globalConfig = config;
  name = "lang.rust";
  description = "Rust development environment";
  config = {
    # blaze (indexable-inc/blaze): young experimental cargo-alternative,
    # `blaze build`, alongside huacnlee/cargo (which keeps working; plain
    # `cargo build` is NOT routed to blaze; blaze has no daemon). Needs a C
    # compiler for linking. Upstream ships arm64-only binaries, so enable
    # only there; `nixpkgs.blaze` is an unrelated C++ library.
    programs.crucible.blaze = {
      enable = lib.elem system [
        "aarch64-linux"
        "aarch64-darwin"
      ];
      extraPackages = [ pkgs.clang ];
    };

    # Stable Rust from crucible, with huacnlee/cargo in place of stock cargo:
    # every project and worktree shares one build directory under
    # ~/.cargo/targets that the fork keeps under the `gc` limits below, so
    # there is no `target` to clean and no compiler cache to run beside it.
    # Projects with a rust-toolchain.toml get their own toolchain from their
    # dev shell.
    programs.crucible.rust = {
      enable = true;
      package = crucible.lib.${system}.rust.toolchain {
        # wasm-pack needs the wasm32 standard library next to the host one.
        targets = [ "wasm32-unknown-unknown" ];
      };

      # C libraries a crate links against (openssl, libiconv) belong in the
      # project's dev shell: installed here they never reach pkg-config or
      # the linker, because nothing points PKG_CONFIG_PATH at the profile.
      extraPackages =
        with pkgs;
        [
          pkg-config
          wasm-pack
          rustlings
        ]
        ++ cargo-plugins;

      # The fork's defaults allow 50 GiB of shared dependencies plus 50 GiB of
      # project builds, which is too much for a laptop disk.
      gc = {
        max-size = "auto";
        shared-max-size = "25 GiB";
        projects-max-size = "25 GiB";
      };

      settings = {
        net.git-fetch-with-cli = true;
        target = lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
          "aarch64-apple-darwin".linker = "clang";
        };
      };
    };
  };
}

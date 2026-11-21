{
  pkgs,
  config,
  lib,
  ...
}:
lib.mkModule {
  globalConfig = config;
  name = "common.packages";
  description = "Common software packages";
  config = {
    environment.systemPackages =
      with pkgs;
      [
        vim
        curl
        wget
        home-manager
        fd
        bc
        git-ignore
        gnumake
        markdown-oxide
        pkg-config
        coreutils
        just
        nixd
        taplo
      ]
      # On macOS `cc` must stay Apple clang from /usr/bin: GCC named `cc` cannot
      # build aws-lc-sys or Objective-C. Rust comes from home-manager's
      # lang.rust, so no cargo or rustc here either; Node.js and pnpm come from
      # lang.node, Python and uv from lang.python, Go from lang.go and Zig from
      # lang.zig; a nixpkgs copy here would shadow them.
      ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ gcc ];
  };
}

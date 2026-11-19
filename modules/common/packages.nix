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
    environment.systemPackages = with pkgs; [
      vim
      curl
      wget
      home-manager
      fd
      bc
      git-ignore
      gnumake
      markdown-oxide
      uv
      go
      pkg-config
      coreutils
      nodejs_24
      python313
      just
      nixd
      taplo
      pnpm
    ]
    # On macOS `cc` must stay Apple clang from /usr/bin: GCC named `cc` cannot
    # build aws-lc-sys or Objective-C. Rust comes from home-manager's
    # lang.rust, so no cargo or rustc here either.
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ gcc ];
  };
}

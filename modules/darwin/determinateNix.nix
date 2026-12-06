{
  inputs,
  pkgs,
  config,
  lib,
  ...
}:
lib.mkModule {
  globalConfig = config;
  name = "darwin.determinateNix";
  description = "Determinate Systems Nix installer configuration";
  config = {
    determinateNix = {
      enable = true;
      customSettings = {
        trusted-users = [
          "root"
          "gaurav"
        ];
        download-buffer-size = 262144000;
        experimental-features = [
          "nix-command"
          "flakes"
          "wasm-builtin"
        ];
        accept-flake-config = true;
        substituters = [
          "https://cache.nixos.org?priority=10"
          "https://nix-community.cachix.org"
        ];
        trusted-public-keys = [
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        ];
        builders-use-substitutes = true;
        max-jobs = "auto";
        fallback = true;
        warn-dirty = false;
      };

      determinateNixd = {
        garbageCollector.strategy = "automatic";
        # Set state = "disabled" if you don't cross-build Linux derivations from coffee
        builder = {
          state = "enabled";
          memoryBytes = 8589934592;
          cpuCount = 4;
        };
      };
    };

    nixpkgs.config = {
      allowUnfree = true;
      allowBroken = true;
    };

    # Prevent macOS fseventsd from emitting live events for /nix/store, which
    # otherwise causes Finder to spike CPU and memory after seeing Nix symlinks.
    # Remove no_log if present because it takes precedence over ignore.
    # Also guard /nix and Xcode DerivedData against Spotlight indexing.
    system.activationScripts.postActivation.text = ''
      mkdir -p /nix/.fseventsd
      rm -f /nix/.fseventsd/no_log
      touch /nix/.fseventsd/ignore
      touch /nix/.metadata_never_index

      if [ -d "/Users/gaurav/Library/Developer/Xcode/DerivedData" ]; then
        touch /Users/gaurav/Library/Developer/Xcode/DerivedData/.metadata_never_index
      fi
    '';
  };
}

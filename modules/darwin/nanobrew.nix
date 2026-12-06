{
  inputs,
  config,
  lib,
  ...
}:
let
  packages = import ./brew-packages.nix;
in
{
  imports = [ inputs.nix-nanobrew.darwinModules.nix-nanobrew ];

  inherit
    (lib.mkModule {
      globalConfig = config;
      name = "darwin.nanobrew";
      description = "macOS nanobrew package manager setup";
      config = {
        # user defaults to system.primaryUser; the package defaults to the
        # prebuilt release binary pinned by the nix-nanobrew input. The
        # module also puts /opt/nanobrew/prefix/bin on PATH.
        nix-nanobrew = {
          enable = true;
          # Moves the listed packages from Homebrew to nanobrew (Homebrew
          # itself stays). Safe to leave on: once moved, it does nothing.
          autoMigrate = true;
          # Like HOMEBREW_NO_ANALYTICS in homebrew.nix.
          telemetry = false;
          # Phase 1 (migration): install and move only. After the first
          # successful switch, set cleanup = "uninstall" and upgrade = true.
          onActivation = {
            cleanup = "none";
            upgrade = false;
          };

          inherit (packages) brews casks masApps;
        };
      };
    })
    options
    config
    ;
}

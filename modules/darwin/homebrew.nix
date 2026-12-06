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
  imports = [ inputs.nix-homebrew.darwinModules.nix-homebrew ];

  inherit
    (lib.mkModule {
      globalConfig = config;
      name = "darwin.homebrew";
      description = "macOS Homebrew package manager setup";
      config = {
        environment = {
          systemPath = [ "/opt/homebrew/bin" ];
          pathsToLink = [ "/Applications" ];
          variables = {
            HOMEBREW_PREFIX = "/opt/homebrew";
            HOMEBREW_CELLAR = "/opt/homebrew/Cellar";
            HOMEBREW_REPOSITORY = "/opt/homebrew";
            HOMEBREW_NO_INSTALL_FROM_API = "0";
            HOMEBREW_INSTALL_FROM_API = "1";
            HOMEBREW_NO_ANALYTICS = "1";
            HOMEBREW_NO_ENV_HINTS = "1";
          };
        };
        nix-homebrew = {
          enable = true;
          user = "gaurav";
          enableRosetta = true;
          autoMigrate = false;
          mutableTaps = false;
          extraEnv = {
            HOMEBREW_VERSION = config.nix-homebrew.package.version;
          };
          taps = {
            "homebrew/homebrew-core" = inputs.homebrew-core;
            "homebrew/homebrew-cask" = inputs.homebrew-cask;
          };
        };

        # Xcode CLT, Rosetta and Xcode setup live in macos-prerequisites.nix.

        # nix-homebrew keeps Homebrew installed either way. nix-darwin's
        # homebrew module (brew bundle) only manages the packages while
        # nanobrew is off; otherwise it would reinstall what nanobrew took over.
        homebrew = {
          enable = !config.modules.darwin.nanobrew.enable;
          global.brewfile = true;
          onActivation = {
            autoUpdate = false;
            cleanup = "uninstall";
            extraFlags = [ "--force" ];
            upgrade = true;
          };
          taps = builtins.attrNames config.nix-homebrew.taps;
          inherit (packages) casks masApps;
          # brew bundle needs mas for masApps.
          brews = packages.brews ++ [ "mas" ];
        };
      };
    })
    options
    config
    ;
}

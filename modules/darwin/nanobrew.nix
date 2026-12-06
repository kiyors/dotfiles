{
  inputs,
  config,
  lib,
  ...
}:
let
  packages = import ./brew-packages.nix;
  nanobrewPrefix = "/opt/nanobrew/prefix";

  # Docker plugins installed by nanobrew. Homebrew's docker bottle looks for
  # plugins under /opt/homebrew, which stays Homebrew's, so they are linked
  # into ~/.docker/cli-plugins, which docker always searches.
  dockerPlugins = lib.intersectLists [ "docker-buildx" "docker-compose" ] packages.brews;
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
        # module also puts /opt/nanobrew/prefix/bin first on PATH.
        nix-nanobrew = {
          enable = true;
          # Moves the listed packages from Homebrew to nanobrew (Homebrew
          # itself stays). Safe to leave on: once moved, it does nothing.
          autoMigrate = true;
          # Like HOMEBREW_NO_ANALYTICS in homebrew.nix.
          telemetry = false;
          onActivation = {
            cleanup = "uninstall"; # removed from the lists = uninstalled
            upgrade = true;
            cleanupCache = true; # nb cleanup: drop downloaded bottles and casks
          };

          inherit (packages) brews casks masApps;
        };

        home-manager.users.${config.system.primaryUser} = hm: {
          home.file = lib.listToAttrs (
            map (
              plugin:
              lib.nameValuePair ".docker/cli-plugins/${plugin}" {
                source = hm.config.lib.file.mkOutOfStoreSymlink "${nanobrewPrefix}/lib/docker/cli-plugins/${plugin}";
              }
            ) dockerPlugins
          );
        };
      };
    })
    options
    config
    ;
}

{
  myLib,
  config,
  pkgs,
  lib,
  ...
}:
myLib.mkHomeModule {
  globalConfig = config;
  name = "cli.nh";
  description = "nh Nix helper tools";
  enableDefault = config.cli.enable or false;
  config = {
    programs.nh = {
      enable = true;
      clean = {
        # On Darwin, modules/darwin/zombie-reaper.nix (coffee system-cleanup)
        # and determinateNixd handle generation retention (5 gens / 14d) and GC.
        # Running nh.clean's separate launchd job on macOS would undercut that.
        enable = !pkgs.stdenv.hostPlatform.isDarwin;
      };
      flake = "${config.home.homeDirectory}/dotfiles";
    };
  };
}

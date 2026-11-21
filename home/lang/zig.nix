{
  myLib,
  config,
  lib,
  pkgs,
  ...
}:
myLib.mkHomeModule {
  globalConfig = config;
  name = "lang.zig";
  description = "Enable Zig development environment";
  config = {
    # The newest stable Zig crucible pins, from ziglang.org.
    programs.crucible.zig = {
      enable = true;
      extraPackages = with pkgs; [
        # nixpkgs' zls follows nixpkgs' zig, not crucible's pin.
        zls # The Language Server (LSP)
      ];
    };
  };
}

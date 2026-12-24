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
    # The newest stable Zig coffee pins, from ziglang.org.
    programs.coffee.zig = {
      enable = true;
      extraPackages = with pkgs; [
        # nixpkgs' zls follows nixpkgs' zig, not coffee's pin.
        zls # The Language Server (LSP)
      ];
    };
  };
}

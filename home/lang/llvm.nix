{
  myLib,
  config,
  pkgs,
  ...
}:
myLib.mkHomeModule {
  globalConfig = config;
  name = "lang.llvm";
  description = "LLVM development environment (clang, lld, LLVM tools)";
  config = {
    # The newest official LLVM release crucible pins with a build for this
    # system. clang and clang++ are wrapped for Nix builds; projects that
    # need another release pin it in their dev shell.
    programs.crucible.llvm = {
      enable = true;
      extraPackages = with pkgs; [
        cmake
        ninja
      ];
    };
  };
}

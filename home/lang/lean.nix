{
  myLib,
  config,
  ...
}:
myLib.mkHomeModule {
  globalConfig = config;
  name = "lang.lean";
  description = "Lean 4 development environment";
  config = {
    # The newest pinned Lean 4 release from leanprover/lean4, with lake,
    # leanc and the bundled clang/LLVM tools. Projects that need another
    # release pin it in their dev shell.
    programs.crucible.lean = {
      enable = true;
    };
  };
}

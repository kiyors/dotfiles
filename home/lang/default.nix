{ inputs, ... }:
{
  imports = [
    # One import for the whole directory: the module is an attrset, so
    # importing it twice (rust.nix and node.nix) declares its options twice.
    inputs.coffee.homeManagerModules.default

    ./go.nix
    ./zig.nix
    ./node.nix
    ./rust.nix
    ./python.nix
    ./php.nix
    ./lua.nix
    ./kotlin.nix
    ./java.nix
    ./llvm.nix
    ./lean.nix
  ];

  # `coffee doctor` checks that the cargo and node on PATH are coffee's and
  # that nothing (rustup, a stale shell, a second pnpm) works against them.
  # The doctor-only build leaves out the network code `update` and `pin` need.
  programs.coffee.cli.enable = true;
}

{ inputs, pkgs, ... }:
{
  imports = [
    # One import for the whole directory: the module is an attrset, so
    # importing it twice (rust.nix and node.nix) declares its options twice.
    inputs.crucible.homeManagerModules.default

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

  # `crucible doctor` checks that the cargo and node on PATH are crucible's and
  # that nothing (rustup, a stale shell, a second pnpm) works against them.
  # The doctor-only build leaves out the network code `update` and `pin` need.
  home.packages = [
    inputs.crucible.packages.${pkgs.stdenv.hostPlatform.system}.crucible
  ];
}

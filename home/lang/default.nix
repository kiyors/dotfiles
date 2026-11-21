{ inputs, ... }:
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
  ];
}

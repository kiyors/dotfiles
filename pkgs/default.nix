{ pkgs, ... }:
{
  coffee = pkgs.callPackage ./coffee.nix { };
  gitprompt = pkgs.callPackage ./gitprompt.nix { };
  zuse = pkgs.callPackage ./zuse.nix { };
}

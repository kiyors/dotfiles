{ pkgs, ... }:
{
  coffee = pkgs.callPackage ./coffee.nix { };
  gitprompt = pkgs.callPackage ./gitprompt.nix { };
  glb-preview = pkgs.callPackage ./glb-preview.nix { };
  leaf = pkgs.callPackage ./leaf.nix { };
  nxnative = pkgs.callPackage ./nxnative.nix { };
  swipeaerospace = pkgs.callPackage ./swipeaerospace.nix { };
  zuse = pkgs.callPackage ./zuse.nix { };
}

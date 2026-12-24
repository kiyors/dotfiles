{ pkgs, ... }:
{
  coffee = pkgs.callPackage ./coffee.nix { };
  gitprompt = pkgs.callPackage ./gitprompt.nix { };
  glb-preview = pkgs.callPackage ./glb-preview.nix { };
  leaf = pkgs.callPackage ./leaf.nix { };
  notebooklm-mcp-cli = pkgs.callPackage ./notebooklm-mcp-cli.nix { };
  nxnative = pkgs.callPackage ./nxnative.nix { };
  nxplay = pkgs.callPackage ./nxplay.nix { };
  sesh = pkgs.callPackage ./sesh.nix { };
  swipeaerospace = pkgs.callPackage ./swipeaerospace.nix { };
  usb-android-tethering = pkgs.callPackage ./usb-android-tethering.nix { };
  zuse = pkgs.callPackage ./zuse.nix { };
}

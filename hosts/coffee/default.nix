# hosts/coffee/default.nix
{
  config,
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    ../../modules
  ];

  ids.gids.nixbld = 350;
  networking = {
    hostName = "coffee";
    computerName = "coffee";
    localHostName = "coffee";
    applicationFirewall = {
      enable = true;
      enableStealthMode = true;
      allowSigned = true;
      allowSignedApp = true;
    };
  };
  system.primaryUser = "gaurav";

  modules = {
    common.packages.enable = true;
    darwin = {
      # Homebrew stays installed (nix-homebrew); nanobrew manages the packages.
      homebrew.enable = true;
      nanobrew.enable = true;
      settings.enable = true;
      packages.enable = true;
      usb-android-tethering.enable = true;
      fonts.enable = true;
      determinateNix.enable = true;
    };
  };

  environment.systemPackages = with pkgs; [
    darwin.cctools
    llvmPackages.bintools
    secretspec
    # nushell
  ];
  environment.shells = [
    # pkgs.nushell
    pkgs.zsh
  ];

  # system.applications = with pkgs; [
  #   superCmd
  # ];

  users.users.gaurav = {
    uid = 501;
    description = "Gaurav";
    home = "/Users/gaurav";
    shell = pkgs.zsh;
  };
}

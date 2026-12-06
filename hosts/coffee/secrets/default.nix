# hosts/coffee/secrets/default.nix
{
  config,
  pkgs,
  inputs,
  ...
}:
{
  sops.secrets =
    let
      sshDir = "${config.home.homeDirectory}/.ssh";
    in
    {
      # Decrypted to sops-nix's default location; home/ssh.nix owns
      # ~/.ssh/config and includes it (see programs.ssh.includes below).
      sshconfig = { };
      github-key = {
        path = "${sshDir}/github";
        mode = "0600";
      };
      signing-key = {
        path = "${sshDir}/key";
        mode = "0600";
      };
      signing-pub-key = {
        path = "${sshDir}/key.pub";
      };
      allowed-signers = {
        path = "${sshDir}/allowed_signers";
      };
      indiefluence-vps = {
        path = "${sshDir}/indiefluence_vps";
        mode = "0600";
      };
      indiefluence-vps-pub = {
        path = "${sshDir}/indiefluence_vps.pub";
      };
      npm_auth_token = { };
    };

  sops.templates.".npmrc" = {
    path = "${config.home.homeDirectory}/.npmrc";
    content = ''
      prefix=${config.home.homeDirectory}/.npm
      //registry.npmjs.org/:_authToken=${config.sops.placeholder.npm_auth_token}
    '';
  };

  # Private host entries come first in ~/.ssh/config, so they win over the
  # defaults from home/ssh.nix.
  programs.ssh.includes = [ config.sops.secrets.sshconfig.path ];
  # ~/.ssh/config used to be the sops-nix symlink; let home-manager replace it.
  home.file.".ssh/config".force = true;
}

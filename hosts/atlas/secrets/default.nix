# Those are my secrets, encrypted with sops
# You shouldn't import this file, unless you edit it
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
      nix_access_tokens = { };
      npm_auth_token = { };
    };

  sops.templates.".npmrc" = {
    path = "${config.home.homeDirectory}/.npmrc";
    content = ''
      prefix=${config.home.homeDirectory}/.npm
      //registry.npmjs.org/:_authToken=${config.sops.placeholder.npm_auth_token}
    '';
  };

  sops.templates."vicinae-secrets.json" = {
    path = "${config.home.homeDirectory}/.config/vicinae/secrets.json";
    content = builtins.toJSON {
      providers = {
        "@knoopx/nix" = {
          preferences = {
            githubToken = config.sops.placeholder.nix_access_tokens;
          };
        };
      };
    };
  };

  systemd.user.services.mbsync.Unit.After = [ "sops-nix.service" ];

  wayland.windowManager.hyprland.settings.exec-once = [ "systemctl --user start sops-nix" ];

  # Private host entries come first in ~/.ssh/config, so they win over the
  # defaults from home/ssh.nix.
  programs.ssh.includes = [ config.sops.secrets.sshconfig.path ];
  # ~/.ssh/config used to be the sops-nix symlink; let home-manager replace it.
  home.file.".ssh/config".force = true;
}

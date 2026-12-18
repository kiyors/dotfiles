{
  myLib,
  config,
  pkgs,
  lib,
  ...
}:
myLib.mkHomeModule {
  globalConfig = config;
  name = "cli.tmux";
  description = "Tmux with custom dotfiles symlink";
  config = {
    home.packages = with pkgs; [
      sesh
      tmuxinator
      yq
    ];
    programs.tmux = {
      enable = true;
    };

    # HM 26.11's programs.tmux writes xdg.configFile."tmux/tmux.conf", which
    # conflicts with the symlinked directory below. Disable it so our
    # dotfiles-managed tmux.conf wins. TPM manages the plugins from there.
    xdg.configFile."tmux/tmux.conf".enable = lib.mkForce false;

    home.file.".config/tmux".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/config/tmux";

    home.file.".config/sesh".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/config/sesh";
  };
}

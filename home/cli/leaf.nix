{
  myLib,
  config,
  pkgs,
  ...
}:
myLib.mkHomeModule {
  globalConfig = config;
  name = "cli.leaf";
  description = "Leaf terminal Markdown previewer and diff viewer";
  enableDefault = config.cli.enable or false;
  config = {
    home.packages = [ pkgs.leaf ];

    home.file.".config/leaf".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/config/leaf";
  };
}

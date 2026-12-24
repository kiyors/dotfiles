{
  myLib,
  config,
  pkgs,
  lib,
  ...
}:
myLib.mkHomeModule {
  globalConfig = config;
  name = "lang.python";
  description = "Python (uv) development environment";
  config = {
    # The newest CPython coffee pins, from python-build-standalone, with uv
    # next to it. uv runs with UV_PYTHON set to this python3 and never
    # downloads or installs one of its own, so no UV_PYTHON here: setting it
    # would override coffee's and the module warns about it. Projects that
    # need another release get it from their dev shell.
    programs.coffee.python = {
      enable = true;
      extraPackages = with pkgs; [
        ruff # Fast linter and formatter
        pyright # Static type checker (LSP)
      ];
    };

    home.sessionVariables = {
      # Faster uv operations
      UV_LINK_MODE = "copy";
    };
  };
}

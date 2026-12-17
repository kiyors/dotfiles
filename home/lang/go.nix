{
  myLib,
  config,
  pkgs,
  ...
}:
myLib.mkHomeModule {
  globalConfig = config;
  name = "lang.go";
  description = "Go development environment";
  config = {
    # The newest Go crucible pins, from go.dev. It defaults to
    # GOTOOLCHAIN=local, so a go.mod that asks for a newer Go is an error
    # instead of a download; projects pin theirs in a dev shell.
    programs.crucible.go = {
      enable = true;
      extraPackages = with pkgs; [
        gopls
        gotools
        golangci-lint
        delve
      ];

      # GOPATH, with its bin (`go install`) on PATH.
      goPath = ".config/go";
    };
  };
}

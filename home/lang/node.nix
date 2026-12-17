{
  myLib,
  config,
  pkgs,
  ...
}:
let
  homeDir = config.home.homeDirectory;
  pnpmHomeDir = ".local/share/pnpm";
  pnpmHome = "${homeDir}/${pnpmHomeDir}";
in
myLib.mkHomeModule {
  globalConfig = config;
  name = "lang.node";
  description = "Node.js, Vite+, pnpm and TypeScript development environment";
  config = {
    # Node.js LTS from crucible (26 today). vp comes with the toolchain, runs
    # this Node.js and never downloads one of its own; pnpm is the exact
    # release crucible pins, also run by this Node.js, instead of nixpkgs'
    # build of the same major.
    programs.crucible.node = {
      enable = true;
      version = "lts";
      vitePlus = true;
      packageManager = "pnpm@12";
      tsrs = true;

      extraPackages = with pkgs; [
        typescript
      ];

      # npm installs --global next to node by default, which is the read-only
      # store, so give it a writable prefix; the module puts its bin on PATH.
      npmPrefix = ".npm";

      # PNPM_HOME, with $PNPM_HOME/bin (where pnpm 12 puts global bins) on PATH.
      pnpmHome = pnpmHomeDir;

      # pnpm 12 reads settings from ~/.config/pnpm/config.yaml, not ~/.npmrc.
      pnpmSettings.storeDir = "${pnpmHome}/store";
    };

    home.sessionVariables = {
      # Suppress experimental and diagnostic warnings (common in Node 24+ with pnpm)
      NODE_OPTIONS = "--disable-warning=ExperimentalWarning --no-warnings";
    };
  };
}

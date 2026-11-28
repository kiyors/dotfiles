{
  myLib,
  config,
  inputs,
  pkgs,
  lib,
  ...
}:
let
  inherit (inputs) crucible;
  inherit (pkgs.stdenv.hostPlatform) system;
  homeDir = config.home.homeDirectory;
  npmGlobalDir = "${homeDir}/.npm";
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
      package = crucible.lib.${system}.node.toolchain {
        vitePlus = true;
        version = "lts";
        packageManager = "pnpm@12";
      };

      extraPackages = with pkgs; [
        typescript
      ];

      # npm installs --global next to node by default, which is the read-only
      # store, so give it a writable prefix; the module puts its bin on PATH.
      npmPrefix = ".npm";

      # PNPM_HOME, with $PNPM_HOME/bin (where pnpm 12 puts global bins) on PATH.
      pnpmHome = pnpmHomeDir;
    };

    home = {
      sessionVariables = {
        # Suppress experimental and diagnostic warnings (common in Node 24+ with pnpm)
        NODE_OPTIONS = "--disable-warning=ExperimentalWarning --no-warnings";
      };

      # npm and pnpm need their global directories to exist before the first
      # global install; neither creates the prefix itself.
      activation.initNode = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        $DRY_RUN_CMD mkdir -p ${npmGlobalDir}/bin ${npmGlobalDir}/lib
        $DRY_RUN_CMD mkdir -p ${pnpmHome}/bin
      '';

      file = {
        # pnpm 12 reads settings from this YAML file, not ~/.npmrc. PNPM_HOME
        # names the global root, so only the store has to be pinned.
        ".config/pnpm/config.yaml".text = ''
          storeDir: ${pnpmHome}/store
        '';
      };
    };
  };
}

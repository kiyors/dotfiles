{
  myLib,
  config,
  pkgs,
  lib,
  ...
}:
myLib.mkHomeModule {
  globalConfig = config;
  name = "editors.neovim";
  description = "Nvim Editor with custom dotfiles symlink";
  config = {
    home.packages = with pkgs; [
      nixfmt
      statix
    ];

    programs.neovim = {
      enable = true;
      withRuby = false;
      withPython3 = true;
      extraPython3Packages =
        ps: with ps; [
          pynvim
          pip
        ];

      extraPackages =
        with pkgs;
        [
          tree-sitter
          lua54Packages.jsregexp
          vscode-langservers-extracted
          tailwindcss-language-server
          fzf
          unzip
          lua
          lua-language-server
          lua53Packages.luacheck
          luajitPackages.jsregexp
          lua51Packages.luarocks-nix
          luarocks
          nixd
          selene
          gopls
          gofumpt
          stylua
          harper
          gnumake
          gcc
          ripgrep
          wordnet
          imagemagick
          ghostscript
          tectonic
          mermaid-cli
          libiconv
        ]
        # Mason's servers (ts_ls, eslint, ...) run on Node.js and need tsc.
        # lang.node provides both; without it, keep neovim's own copies off
        # the system profile instead of shadowing a toolchain in the profile.
        ++ lib.optionals (!config.lang.node.enable) [
          nodejs_26
          typescript
        ]
        # Likewise uv (Mason's Python servers) comes from lang.python and go
        # (gopls, gofumpt) from lang.go when they are on.
        ++ lib.optionals (!config.lang.python.enable) [ uv ]
        ++ lib.optionals (!config.lang.go.enable) [ go ];

      extraWrapperArgs = [
        "--suffix"
        "LIBRARY_PATH"
        ":"
        "${lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib ]}"
      ];
    };

    # Disable HM-managed init.lua to allow symlinking the whole nvim directory
    xdg.configFile."nvim/init.lua".enable = lib.mkForce false;
    xdg.configFile."nvim".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/config/nvim";
  };
}

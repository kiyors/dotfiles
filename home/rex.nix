{
  myLib,
  config,
  pkgs,
  inputs,
  ...
}:
let
  configDir = "${config.home.homeDirectory}/dotfiles/config/rex";

  # Kept as individual links so ~/.config/rex stays a real directory. The Rex
  # ssh guard writes ~/.config/rex/ssh_config there, and it should not end up
  # inside the dotfiles repository.
  configFiles = [
    "actions.lua"
    "dev.lua"
    "hosts.lua"
    "init.lua"
    "keys.lua"
    "lib/gh_repos.lua"
    "lib/presets.lua"
    "lib/project_prompts.lua"
    "lib/session_sources.lua"
    "lib/ui.lua"
    "lib/url_extract.lua"
    "modes.lua"
    "navigation.lua"
    "projects.lua"
    "resume.lua"
    "sessions.lua"
    "templates.lua"
    "url.lua"
    "util.lua"
  ];
in
myLib.mkHomeModule {
  globalConfig = config;
  name = "terminal.rex";
  description = "Rex terminal multiplexer, with a personal server on Linux";
  imports = [ inputs.rex.homeModules.default ];
  config = {
    # Installs rex plus its terminfo entry, and adds the SSH TERM guard to
    # ~/.ssh/config (home/ssh.nix enables programs.ssh).
    programs.rex.enable = true;

    # The repo owns ~/.config/rex. Leave programs.rex.config unset so the
    # module does not also write init.lua from the Nix store.
    programs.rex.config = null;

    # Link the Lua files out of the store so edits in the repository take
    # effect without a rebuild, as with the other app configs. Requiring a
    # sibling file only works if that sibling is present beside init.lua, so
    # every file is linked into ~/.config/rex/.
    xdg.configFile = builtins.listToAttrs (
      map (file: {
        name = "rex/${file}";
        value.source = config.lib.file.mkOutOfStoreSymlink "${configDir}/${file}";
      }) configFiles
    );

    # The Rex app runs the server on macOS; elsewhere keep a personal one up.
    services.rex.enable = pkgs.stdenv.hostPlatform.isLinux;
  };
}

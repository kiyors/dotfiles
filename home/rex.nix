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
    "hosts.lua"
    "init.lua"
    "keys.lua"
    "modes.lua"
    "navigation.lua"
    "resume.lua"
    "sessions.lua"
    "templates.lua"
    "url.lua"
    "util.lua"
  ];

  rexFzfUrlSrc = pkgs.fetchFromGitHub {
    owner = "devert";
    repo = "rex-fzf-url";
    rev = "a410d1f9f492f106f8ab0e392346427352cc0d1c";
    hash = "sha256-6rIdPJhvnAns7oACnjwajXIOgyQizSe/od32DYQfaRs=";
  };

  # Fix two UX issues in upstream rex-fzf-url:
  # 1) Empty state used a 1-row popup after a 1s wait-resize stall, clipping text.
  # 2) Passing --height after wait-resize could clip URLs on the first open in a
  #    window before the size cache was warm; full-pane fzf redraws cleanly on SIGWINCH.
  rexFzfUrl = pkgs.runCommandLocal "rex-fzf-url-patched" { } ''
    cp -r ${rexFzfUrlSrc} "$out"
    chmod -R u+w "$out"

    substituteInPlace "$out/init.lua" \
      --replace-fail \
        'local bounds = popup_bounds(where, width + 2 * layout.side_cols, function(cols)
    return list_rows(urls, cols) + layout.extra_rows
  end)' \
        'local bounds = popup_bounds(where, math.max(width + 2 * layout.side_cols, 52), function(cols)
    return math.max(list_rows(urls, cols) + layout.extra_rows, 8)
  end)' \
      --replace-fail \
        'open_popup(where, popup_bounds(where, width_of(message) + 2, 1),' \
        'open_popup(where, popup_bounds(where, math.max(width_of(message) + 6, 30), 3),'

    substituteInPlace "$out/bin/picker.sh" \
      --replace-fail \
        'if wait_resize "''${FZF_URL_CACHE:-}" "''${FZF_URL_MEASURE:-}" && height=$(fzf_height); then
    height_args=(--height "$height")
fi' \
        'resized=1'

    substituteInPlace "$out/bin/message.sh" \
      --replace-fail \
        'wait_resize' \
        'sleep 0.08' \
      --replace-fail \
        '\033[?25l %s' \
        '\033[?25l\n  %s\n'
  '';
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
    xdg.configFile =
      (builtins.listToAttrs (
        map (file: {
          name = "rex/${file}";
          value.source = config.lib.file.mkOutOfStoreSymlink "${configDir}/${file}";
        }) configFiles
      ))
      // {
        "rex/plugins/rex-fzf-url".source = rexFzfUrl;
      };

    # The Rex app runs the server on macOS; elsewhere keep a personal one up.
    services.rex.enable = pkgs.stdenv.hostPlatform.isLinux;
  };
}

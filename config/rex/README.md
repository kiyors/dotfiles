# Rex configuration

Rex ships with no `init.lua`. A fresh install starts with the shortcuts and
behavior built into the client, so there is no default file to copy. The
stock keyboard map is captured in [defaults.md](defaults.md) so changes here
have a reference point.

`init.lua` is the entry point. Rex loads files beside it with `require`, so
the configuration is split by concern:

| File               | Purpose                                                                                                                                                     |
| ------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `init.lua`         | Loads the other files, in order.                                                                                                                            |
| `keys.lua`         | Key sequences and declarative shortcuts.                                                                                                                    |
| `modes.lua`        | Modal key tables, such as resize mode.                                                                                                                      |
| `navigation.lua`   | Foreground-aware `Ctrl+H/J/K/L` pane navigation and TUI pass-through.                                                                                       |
| `actions.lua`      | Custom Lua actions (`float_minimize_restore`).                                                                                                              |
| `util.lua`         | Shared path, executable, block-cwd, filesystem, zoxide, and session helpers.                                                                                |
| `lib/`             | Internal helper modules: `ui.lua`, `presets.lua`, `session_sources.lua`, `gh_repos.lua`, `project_prompts.lua`, and `url_extract.lua`.                      |
| `sessions.lua`     | Session finder/creator (`find_session` on `Alt+F`) and repo-root jump (`open_repo_root_session` on `Ctrl+A g`).                                             |
| `templates.lua`    | Layout template sessions (`new_template_session` on `Ctrl+A t`, ported from tmuxinator templates).                                                          |
| `projects.lua`     | Create dirs (`new_dir`), scaffold crucible (`new_project`) or CLI (`new_project_cmd`) projects, or fuzzy-pick/clone GitHub repos (`clone_repo`) on `Alt+N`. |
| `dev.lua`          | Listening port opener (`open_port`, `Ctrl+A o`), OSC 7501 status jumper (`focus_program_status`, `Ctrl+A a`), and `git_new_branch` (`Ctrl+A Shift+B`).      |
| `url.lua`          | Native `rex.ui.pick` URL picker (`Cmd+Y` to open, `Ctrl+A y` to copy, palette for multi-select).                                                            |
| `hosts.lua`        | Other Rex servers declared from this repository. Empty until you add endpoints.                                                                             |
| `resume.lua`       | Changes to Rex's built-in program-resume rules. Adds an SSH resume rule; see the comments for the other examples.                                           |
| `catppuccin-mocha` | Ghostty-format color theme imported into Rex.app (`rex -C <client> do client.theme.import path=...`).                                                       |

The active files only describe changes on top of the client defaults. See
`defaults.md` for the stock shortcuts. `hosts.lua` starts as commented
examples; add hosts when the endpoints exist. `resume.lua` keeps Rex's
built-in rules and adds one SSH rule. Keymaps, modes, actions, hosts, and
resume rules are the surfaces Rex exposes to Lua; appearance, theme, and
icon settings live in the Rex app (`client.theme.import`, `client.setting.*`).

`Ctrl+A m` minimizes a floating pane, restores a hidden one (opening a picker
when several are hidden), or opens a new floating pane if none exist. Tiled
panes are never minimized. `Cmd+Y` opens the native `pick_url` picker to open a
URL from scrollback; `Ctrl+A y` opens the same picker to copy one.

Rex is used directly, not as a tmux client: there is no tmux dependency here.
`Alt+S` uses Rex's built-in `session.switch`, `Alt+F` (`find_session`)
reads sesh config, `zoxide`, and scans `~` for directories and git repos, and
also lists active sessions, to open or create native Rex sessions. `Alt+N`
(`new_workspace`) creates a directory, scaffolds a `crucible` project (with
`git init`), or clones a repo, registers it in `zoxide`, and opens a session.

## Ownership

`home/rex.nix` makes every Lua file in this directory a live symlink in
`~/.config/rex/` with `mkOutOfStoreSymlink`. Rex does not watch for edits, so
run `rex config reload` to apply a change to a running server.

Do not set `programs.rex.config` in Nix as well. It writes
`~/.config/rex/init.lua` from the Nix store and would fight the symlink.

When adding a new Lua file, add its name to `configFiles` in `home/rex.nix` so
it is linked into place. Rex resolves `require` beside `init.lua`, not beside
the repository. The files are linked individually rather than linking the whole
directory, because Rex writes its SSH guard to `~/.config/rex/ssh_config` and
that generated file should stay out of the repository.

## Checking changes

```sh
rex config check
rex config reload
rex keymap
```

`rex config check` validates the files without touching the running server.
`rex keymap` shows the merged result of the client defaults, this
configuration, and shortcuts set in the app.

## Linux server

On Linux, `home/rex.nix` enables `services.rex`, a systemd user service named
`rex`. It starts when the user logs in. `hades` also sets
`users.users.gaurav.linger = true`, so its server stays available without an
interactive login. On another host, add the same option or run
`loginctl enable-linger gaurav` once.

macOS uses the Rex app's own server instead, so the service is off there.

## Hosts

`hosts.lua` declares servers, but the Rex app also stores hosts added with
`rex hosts add` in the account's home overlay. Declared hosts are versioned
with this repository; stored hosts are shared by every device that follows the
same home and are not part of the dotfiles.

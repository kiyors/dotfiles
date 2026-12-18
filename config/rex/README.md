# Rex configuration

Rex ships with no `init.lua`. A fresh install starts with the shortcuts and
behavior built into the client, so there is no default file to copy. The
stock keyboard map is captured in [defaults.md](defaults.md) so changes here
have a reference point.

`init.lua` is the entry point. Rex loads files beside it with `require`, so
the configuration is split by concern:

| File | Purpose |
| --- | --- |
| `init.lua` | Loads the other files, in order. |
| `keys.lua` | Key sequences and shortcuts. |
| `modes.lua` | Modal key tables, such as resize mode. |
| `actions.lua` | Custom Lua actions. |
| `hosts.lua` | Other Rex servers declared from this repository. Empty until you add endpoints. |
| `resume.lua` | Changes to Rex's built-in program-resume rules. Adds an SSH resume rule; see the comments for the other examples. |

The active files only describe changes on top of the client defaults. See
`defaults.md` for the stock shortcuts. `hosts.lua` starts as commented
examples; add hosts when the endpoints exist. `resume.lua` keeps Rex's
built-in rules and adds one SSH rule. Keymaps, modes, actions, hosts, and
resume rules are the surfaces Rex exposes to Lua; appearance and notification
settings stay in the app.

The Ctrl+A layer includes `Ctrl+A g` for the dotfiles repository.
`Ctrl+A m` minimizes the focused floating pane, or restores a hidden one;
with several hidden floats it opens a picker. Tiled panes are never touched.

Rex is used directly, not as a tmux client: there is no tmux or sesh action
or keybinding here. The tmux/sesh setup elsewhere in the dotfiles is
independent of Rex.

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

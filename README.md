# Dotfiles

Personal Nix flakes configuration managing development tools, window managers, shells, custom Rust utilities, and secrets across macOS and Linux.

## Preview

![Neovim Configuration](https://raw.githubusercontent.com/kiyors/dump/refs/heads/main/dotfiles/nvim-config-preview.webp)

## Hosts

| Host     | Platform       | Role        | Highlights                                                                 |
| -------- | -------------- | ----------- | -------------------------------------------------------------------------- |
| `atlas`  | `x86_64-linux` | Workstation | NixOS, KDE Plasma 6 + Hyprland, Waybar, Vicinae, SwayNC/SwayOSD            |
| `titan`  | `x86_64-linux` | Workstation | NixOS with CachyOS kernel, KDE Plasma 6 + Hyprland, Waybar, Vicinae        |
| `hades`  | `x86_64-linux` | Server      | Headless NixOS, Disko partitioning, Docker, OpenSSH, Rex server            |
| `coffee` | `aarch64-darwin` | MacBook   | nix-darwin, Determinate Nix, AeroSpace, nanobrew + Homebrew, launchd jobs |

## Highlights

- **Custom module system** (`lib/moduleHelper.nix`): `mkModule` (`modules.<name>.enable`) and `mkHomeModule` (`<name>.enable`) make every feature toggleable per host with cascading `enableDefault` groups.
- **Unified host generation** (`lib/configHelper.nix`): one `hosts` attrset in [flake.nix](flake.nix) produces `nixosConfigurations`, `darwinConfigurations`, and standalone `homeConfigurations`.
- **Live-editable configs**: raw tool configs under `config/` are linked with `mkOutOfStoreSymlink` so edits take effect without rebuilding.
- **Declarative secrets** (`sops-nix` + `age`): encrypted secrets live in `secrets/secrets.yaml` and are wired per host with `hosts/<host>/secrets/`.
- **Local Rust workspace** (`crates/`):
  - `coffee` (also symlinked as `co`): developer cleanup, orphan reaper, disk reporter, health checker, and self-maintained package updater (`pkgs/` / `overlays/`).
  - `gitprompt`: zero-dependency git branch and dirty indicator for fast shell prompts.
- **Consistent theming**: Catppuccin Mocha across shell, editors, terminal, multiplexer, and CLI tools.

## What We Use

### Window Managers, Desktop & UI

- **Linux (`atlas`, `titan`)**: KDE Plasma 6 (SDDM) + [Hyprland](https://hyprland.org/), Waybar, SwayNC, SwayOSD, [Vicinae](https://github.com/vicinaehq/vicinae), `impala` (Wi-Fi TUI), `bluetui` (Bluetooth TUI)
- **macOS (`coffee`)**: [AeroSpace](https://github.com/nikitabobko/AeroSpace) with `autoraise` and `swipeaerospace`, [Vicinae](https://github.com/vicinaehq/vicinae), `usb-android-tethering`
- **Theme**: Catppuccin Mocha across shell, editors, terminal, multiplexer, and CLI tools
- **Fonts** (`lib/fonts.nix`): JetBrainsMono Nerd Font, Inter, Lato, Roboto, Work Sans, Comic Neue

### Terminals, Editors & Multiplexers

- **Terminals**: [Ghostty](https://ghostty.org/), [Rex](https://pkgs.superlogical.com/rex/nix/stable.tar.gz) (native app on macOS, lingering user server on Linux)
- **Multiplexing & sessions**: Rex, `tmux` (`atlas`/`titan`; disabled on `coffee`), `sesh` (packaged in `pkgs/sesh.nix`)
- **Editors**: [Neovim](config/nvim/README.md) (git submodule), [Zed](https://zed.dev/), Kate (`atlas`/`titan`); VS Code module also available

### Shell & Prompt

- **Shell**: Zsh with [Sheldon](https://github.com/rossmacarthur/sheldon) (`zsh-defer`, `zsh-vi-mode`, `zsh-autosuggestions`, `fzf-tab`, `zsh-autopair`, `zsh-completions`, `zsh-syntax-highlighting`, `zsh-history-substring-search`, `history-search-multi-word`, `zsh-pnpm-completions`)
- **Prompt & navigation**: `gitprompt` (zero-dep Rust git status indicator), `atuin`, `direnv`, `zoxide`, `fzf`, `carapace`, `starship` (`atlas`/`titan`)
- **Core shell utilities**: `ripgrep`, `fd`, `eza`, `bat`, `vivid`, `yq`, `tldr`
- **Nushell**: config lives in `config/nushell/`, currently commented out in `home/default.nix`

### CLI, Git & Developer Tooling

- **CLI tools**: `btop` (`btop-cuda`), `fastfetch`, `leaf` (Markdown previewer & diff viewer), `nh`, `yazi`, `lazydocker`, `just`, `git-ignore`, `coreutils`, `curl`, `wget`, `bc`, `gnumake`, `pkg-config`
- **Git & VCS**: `git`, `delta`, `git-cliff`, `git-open`, `gh`, `lazygit` (`jujutsu` module available)
- **LSPs, formatters & checks**: `nixd`, `nixfmt`, `taplo`, `markdown-oxide`, `harper`, `luarocks`
- **Secrets & security**: `sops`, `age`, `sops-nix`, `secretspec` (`coffee`)
- **Languages** (`home/lang/`, managed alongside `inputs.coffee`):
  - `coffee`: Rust, Node.js, Go, Zig, Python, Lua, Lean, LLVM
  - `atlas` / `titan`: Rust, Node.js, Lua
  - Available modules: Java, Kotlin, PHP (Composer / Laravel)
- **AI & coding tools**: `gemini-cli` (`atlas`/`titan`), `notebooklm-mcp-cli` (`coffee`); macOS also installs `claude-code`, `codex`, `opencode`, `antigravity` / `antigravity-cli`, `chatgpt`, `google-gemini`, `t3-code`

### macOS Apps & Packages (`nanobrew` + `nix-homebrew`)

Managed via the shared list in [modules/darwin/brew-packages.nix](modules/darwin/brew-packages.nix):

- **GUI casks**: Ghostty, Rex, Obsidian, Spotify, IINA, Blip, Google Chrome, Brave, ChatGPT, Google Gemini, T3 Code, Claude Code, Codex, Antigravity, Wispr Flow, Vorssaint, Android File Transfer
- **Formulae**: Mole (`mo`), `bun`, `opencode`, `docker`, `docker-buildx`, `docker-compose`, `docker-credential-helper`, `container`, `sqlc`, `tree-sitter`, `tree-sitter-cli`, `xcodegen`, `libiconv`
- **Mac App Store (`mas`)**: Xcode, Apple Developer, TestFlight, WhatsApp Messenger
- **Host extras**: `rayburst`, `glb-preview`, `notebooklm-mcp-cli` (`coffee`); `docker`, `openssh`, `disko` (`hades`)

### Custom Packages & Overlays (`pkgs/`, `overlays/`)

- **Local Rust crates** (`crates/`): `coffee` (`co`) maintenance CLI, `gitprompt`
- **Custom derivations installed on hosts**: `leaf`, `swipeaerospace`, `usb-android-tethering`, `glb-preview`, `notebooklm-mcp-cli` (plus `rayburst` via overlay)
- **Additional derivations in `pkgs/`**: `sesh`, `zuse`, `nxnative`, `nxplay`

## Repository Layout

```text
dotfiles/
├── flake.nix          # Flake inputs, host definitions, outputs
├── lib/               # mkModule/mkHomeModule, host builders, shared fonts
├── hosts/             # Per-host system, home, hardware, and secret wiring
├── modules/           # System modules (common/, nixos/, darwin/)
├── home/              # Home Manager modules (cli/, editor/, git/, lang/, shell/, ...)
├── config/            # Raw configs symlinked into ~/.config (nvim, rex, zsh, ...)
├── crates/            # Rust workspace (coffee, gitprompt)
├── pkgs/              # Custom Nix derivations
├── overlays/          # Nixpkgs overlays and patches
├── scripts/           # Helper scripts (verify-reaper.sh, patch-mole.sh)
├── secrets/           # SOPS-encrypted secrets
└── docs/              # Guides and operational documentation
```

## Quick Start

```bash
git clone --recurse-submodules https://github.com/kiyors/dotfiles.git ~/dotfiles
cd ~/dotfiles
```

Ensure `~/.config/sops/age/keys.txt` is in place before building hosts that import `./secrets` (`atlas`, `titan`, `coffee`), then switch with `nh` or the standard rebuild commands:

```bash
# macOS
nh darwin switch . -H coffee

# NixOS
nh os switch . -H atlas   # or titan, hades
```

See [docs/installation.md](docs/installation.md) for first-time bootstrap steps and troubleshooting.

## Documentation

- [docs/installation.md](docs/installation.md) — prerequisites, cloning, macOS/NixOS bootstrap, `nh` and fallback rebuild commands, troubleshooting.
- [docs/secrets.md](docs/secrets.md) — `sops-nix` and `age` setup, local key storage, secret declarations, key rotation.
- [docs/sops-roadmap.md](docs/sops-roadmap.md) — plan for moving from a single age key to per-host keys and hardware-backed master keys.
- [docs/system-maintenance.md](docs/system-maintenance.md) — `coffee` / `co` CLI, macOS `launchd` jobs (`zombie-reaper`, `system-cleanup`), diagnostics, verification, and `coffee up`.
- [CONTRIBUTING.md](CONTRIBUTING.md) — architecture, module system conventions, and adding new modules or hosts.
- Component docs: [config/nvim/README.md](config/nvim/README.md), [config/rex/README.md](config/rex/README.md), [config/amane/README.md](config/amane/README.md).

## License

Licensed under the [MIT License](LICENSE).

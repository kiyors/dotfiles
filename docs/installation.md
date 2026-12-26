# Installation

Platform-specific setup instructions, macOS permission setup, and fixes for common bootstrap issues.

> **Prerequisites:** `git`, an internet connection, and administrator (`sudo`) access. On macOS, sign in to the Mac App Store first if you want `masApps` (`Xcode`, `Apple Developer`, `TestFlight`, `WhatsApp Messenger`) to install during activation.

---

## 1. Install Nix

You can use either the **Determinate Nix Installer** (the current default for `coffee`) or the official **`NixOS/nix-installer`**.

### Option A: Determinate Nix Installer (Default for `coffee`)

```bash
curl -fsSL https://install.determinate.systems/nix | sh -s -- install
```

`modules/darwin/determinateNix.nix` configures `determinateNix` with `nix-command`, `flakes`, and `wasm-builtin`, plus the NixOS and `nix-community` substituters.

### Option B: Official `NixOS/nix-installer`

From [github.com/NixOS/nix-installer](https://github.com/NixOS/nix-installer):

```bash
# Standard install
curl -sSfL https://channels.nixos.org/nix-latest/nix-installer | sh -s -- install

# Or install with flakes enabled right away (recommended)
curl -sSfL https://channels.nixos.org/nix-latest/nix-installer | sh -s -- install --enable-flakes
```

If you already installed without `--enable-flakes`, enable flakes manually:

```bash
mkdir -p ~/.config/nix
printf 'experimental-features = nix-command flakes\n' >> ~/.config/nix/nix.conf
```

(Or add `experimental-features = nix-command flakes` to `/etc/nix/nix.custom.conf` / `/etc/nix/nix.conf`, or pass `--extra-experimental-features "nix-command flakes"` to `nix` commands.)

> **Required host config change when using `NixOS/nix-installer` on macOS (`coffee`):**
>
> `coffee` currently assumes Determinate Nix. If you use `NixOS/nix-installer` instead, update these two files **before** rebuilding so `nix-darwin` manages Nix cleanly without conflicting with `determinateNix`:
>
> 1. In [`hosts/coffee/default.nix`](../hosts/coffee/default.nix), replace `determinateNix.enable = true;` with `nix.enable = true;` (this switches from `modules/darwin/determinateNix.nix` to `modules/darwin/nix.nix`, which enables `nix-command` and `flakes` declaratively).
> 2. In [`lib/configHelper.nix`](../lib/configHelper.nix), remove (or conditionally guard) `inputs.determinate.darwinModules.default` in `mkDarwinHost`.
> 3. Confirm your `nixbld` group ID matches `ids.gids.nixbld = 350;` in `hosts/coffee/default.nix`:
>    ```bash
>    dscl . -read /Groups/nixbld PrimaryGroupID
>    ```
>    If it differs, update `ids.gids.nixbld` to match the output.

Restart your shell after installing Nix so `nix` is on `PATH`.

---

## 2. Set Up the SOPS Age Key

Hosts that import `./secrets` (`atlas`, `titan`, and `coffee`) require the `age` private key **before** switching, or `sops-nix` activation will fail to decrypt secrets.

1. Follow [Secrets & SOPS](secrets.md) to generate or restore your key.
2. Save it at `~/.config/sops/age/keys.txt` with strict permissions:

```bash
mkdir -p ~/.config/sops/age
chmod 700 ~/.config/sops/age
# place your private key at ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt
```

---

## 3. Clone the Repository

Clone into **`~/dotfiles`** (required because `mkOutOfStoreSymlink` paths point to `${config.home.homeDirectory}/dotfiles/config/...`):

```bash
git clone --recurse-submodules https://github.com/kiyors/dotfiles.git ~/dotfiles
cd ~/dotfiles
```

> **If `config/nvim` fails to clone on a fresh machine:** `.gitmodules` points the `config/nvim` submodule at `git@github.com:kiyors/nvim.git` (SSH). If your GitHub SSH key is not deployed yet, clone without submodules first, bootstrap so `sops-nix` deploys `~/.ssh/github`, and then initialize the submodule:
>
> ```bash
> git clone https://github.com/kiyors/dotfiles.git ~/dotfiles
> cd ~/dotfiles
> # After first switch (once ~/.ssh/github is deployed):
> git submodule update --init --recursive
> ```
>
> Or temporarily override SSH to HTTPS for the submodule clone (if the repo is publicly accessible):
>
> ```bash
> git -c url."https://github.com/".insteadOf="git@github.com:" submodule update --init --recursive
> ```

---

## 4. Available Hosts

| Host     | Platform         | Rebuild target | Home Manager target | Notes                                                        |
| -------- | ---------------- | -------------- | ------------------- | ------------------------------------------------------------ |
| `coffee` | `aarch64-darwin` | `.#coffee`     | `.#gaurav@coffee`   | nix-darwin, Determinate Nix, nanobrew + Homebrew             |
| `atlas`  | `x86_64-linux`   | `.#atlas`      | `.#gaurav@atlas`    | NixOS workstation (Plasma 6 + Hyprland)                      |
| `titan`  | `x86_64-linux`   | `.#titan`      | `.#gaurav@titan`    | NixOS workstation (CachyOS kernel, Plasma 6 + Hyprland)      |
| `hades`  | `x86_64-linux`   | `.#hades`      | `.#gaurav@hades`    | Headless NixOS server (uses `disko`; no host `secrets/` yet) |

---

## 5. Bootstrap & First Build

### macOS (`nix-darwin`)

Before your very first `darwin-rebuild`, move aside stock macOS shell rc files if `nix-darwin` refuses to overwrite them (see [Common Install Problems](#common-install-problems--fixes) below).

When `darwin.homebrew` or `darwin.nanobrew` is enabled, `modules/darwin/macos-prerequisites.nix` runs during pre-activation to install/configure Xcode Command Line Tools, Rosetta 2, and (once `Xcode.app` finishes downloading) `xcode-select`, first-launch components, and the Metal Toolchain.

First-time bootstrap:

```bash
sudo nix run nix-darwin/master#darwin-rebuild -- switch --flake .#coffee
```

Subsequent rebuilds:

```bash
sudo darwin-rebuild switch --flake .#coffee
```

### Linux (NixOS)

```bash
# Replace 'atlas' with 'titan' or 'hades' as appropriate
sudo nixos-rebuild switch --flake .#atlas
```

For `hades`, review `hosts/hades/disko-config.nix` and `hosts/hades/default.nix` (static IP, network interface name, and SSH settings) before deploying.

---

## 6. Rebuilding with `nh` (Recommended)

`home/cli/nh.nix` enables `nh` with `programs.nh.flake` pointing to `~/dotfiles`.

```bash
# macOS (nix-darwin)
nh darwin switch . -H coffee

# Linux (NixOS)
nh os switch . -H atlas     # or titan, hades

# Standalone Home Manager
nh home switch . -c gaurav@coffee
```

> On macOS, `programs.nh.clean.enable` is intentionally `false` because `modules/darwin/zombie-reaper.nix` (`coffee system-cleanup`) and `determinateNixd` manage cleanup and generation retention. See [System Maintenance](system-maintenance.md).

### Fallback / Verification Commands

```bash
# Standalone Home Manager
home-manager switch --flake .#gaurav@coffee

# Manual nix-darwin build + switch
nix build .#darwinConfigurations.coffee.system
./result/sw/bin/darwin-rebuild switch --flake .#coffee

# Validate flake evaluation
nix flake check
```

---

## 7. macOS Permissions (Terminal & Desktop Apps)

macOS protects user data, automation, and local networking via TCC. Because macOS does not allow scripts to silently grant TCC permissions, open each Privacy & Security pane directly and toggle access for your terminal (`Ghostty`, `Rex`, or `Terminal.app`) and helper apps:

```bash
# Full Disk Access — needed by Ghostty / Rex so `coffee clean --deep`,
# `coffee space`, `coffee doctor`, and `mo clean` can inspect caches & Trash
# without "Operation not permitted".
open "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"

# Developer Tools — allows your terminal to run local dev builds faster
open "x-apple.systempreferences:com.apple.preference.security?Privacy_DevTools"

# Accessibility — required for AeroSpace, AutoRaise, and SwipeAeroSpace
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

# Automation — required for `osascript` notifications (`coffee`) & app control
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"

# Local Network (macOS Sequoia+) — required for SSH/LAN access to hosts like hades
open "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork"

# Files and Folders — if you skip Full Disk Access, allow Desktop/Documents/Downloads
open "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"
```

Recommended apps to enable:

| App                                     | Permissions                                                                    |
| --------------------------------------- | ------------------------------------------------------------------------------ |
| **Ghostty** / **Rex** / **Terminal**    | Full Disk Access (or Files & Folders), Developer Tools, Automation, Local Network |
| **AeroSpace** / **AutoRaise** / **SwipeAeroSpace** | Accessibility                                                                  |
| **Vicinae**                             | Accessibility (if using window/hotkey actions)                                 |

After granting permissions, restart the terminal (or app) for them to take effect.

If a permission stops working after an app update/reinstall, reset its TCC entry so macOS re-prompts cleanly (replace the bundle ID as needed):

```bash
# Example: check an app's bundle ID
osascript -e 'id of app "Ghostty"'

# Reset a stuck permission (e.g. AllFiles, Accessibility, AppleEvents)
tccutil reset Accessibility <bundle-id>
tccutil reset AppleEvents <bundle-id>
```

---

## 8. Post-Install Checklist

1. **Git identity**: verify `name`, `email`, and `signingkey` in `config/git/config` (especially if forking).
2. **Shell**: Zsh is configured as the default shell on `atlas`, `titan`, `hades`, and `coffee`. (Nushell config lives in `config/nushell/` but is currently disabled in `home/default.nix`.)
3. **Submodule**: if you skipped submodules during clone, run `git submodule update --init --recursive` now that `~/.ssh/github` is deployed.
4. **Secrets**: if you added or rotated keys in `secrets/secrets.yaml`, re-run the switch command so `sops-nix` deploys them.
5. **macOS checks** (`coffee`):
   ```bash
   coffee doctor                  # Check disk, tools, Mole, /tmp, and launchd jobs
   ./scripts/patch-mole.sh        # Patch Mole for pnpm/monorepos & extra purge targets
   ./scripts/verify-reaper.sh     # Verify org.nixos.zombie-reaper is loaded & configured
   ```

---

## Common Install Problems & Fixes

### 1. `nix-darwin` refuses to overwrite `/etc/zshrc`, `/etc/zprofile`, `/etc/bashrc`, or `/etc/nix/nix.conf`

Back up the stock files once, then re-run `darwin-rebuild`:

```bash
for f in /etc/zshrc /etc/zprofile /etc/bashrc /etc/nix/nix.conf; do
  [ -f "$f" ] && [ ! -L "$f" ] && sudo mv "$f" "$f.before-nix-darwin"
done
```

### 2. `nixbld` GID mismatch on macOS

`hosts/coffee/default.nix` pins `ids.gids.nixbld = 350;`. If your Nix installer created `nixbld` with a different GID (for example `30000`), `darwin-rebuild` fails during activation. Check the actual GID:

```bash
dscl . -read /Groups/nixbld PrimaryGroupID
```

Either update `ids.gids.nixbld` in `hosts/coffee/default.nix` to match, or recreate/align the installer setup.

### 3. Determinate Nix vs `darwin.nix` conflict

Never enable both `modules.darwin.determinateNix.enable` and `modules.darwin.nix.enable`. Determinate Nix manages `/etc/nix/nix.conf` itself; `NixOS/nix-installer` uses `nix-darwin`'s `nix.*` options. See [Option B in Section 1](#option-b-official-nixosnix-installer) for both files to change (`hosts/coffee/default.nix` and `lib/configHelper.nix`).

### 4. `config/nvim` submodule fails with `Permission denied (publickey)`

`.gitmodules` uses `git@github.com:kiyors/nvim.git`. Clone the main repo without `--recurse-submodules`, switch once so `sops-nix` deploys `~/.ssh/github`, then run `git submodule update --init --recursive` (or override SSH to HTTPS as shown in [Section 3](#3-clone-the-repository)).

### 5. SOPS decryption error during activation

Confirm the key exists, is readable only by you, and matches `.sops.yaml`:

```bash
ls -la ~/.config/sops/age/keys.txt
age-keygen -y ~/.config/sops/age/keys.txt
```

It must have mode `-rw-------` (`0600`) inside a `drwx------` (`0700`) directory. See [Secrets & SOPS](secrets.md).

### 6. Home Manager fails on existing files or `.backup` collisions

`lib/configHelper.nix` enables numbered `.backup` files on macOS and `.backup` on Linux. On NixOS, if an older `*.backup` file already exists, move or remove the conflicting file and re-run the switch. If `~/.ssh/config` previously pointed to a manual file or old sops symlink, `hosts/*/secrets/default.nix` sets `home.file.".ssh/config".force = true` so Home Manager can replace it.

### 7. New files ignored by Nix evaluation

Nix flakes only evaluate git-tracked files. Stage any new file before building:

```bash
git add <path>
```

### 8. `experimental-features` errors (`nix-command` / `flakes`)

Pass them once to bootstrap, or enable them permanently in `~/.config/nix/nix.conf`:

```bash
sudo nix --extra-experimental-features "nix-command flakes" run nix-darwin/master#darwin-rebuild -- switch --flake .#coffee
```

### 9. Xcode CLT, Rosetta 2, or Xcode first-launch errors on macOS

`modules/darwin/macos-prerequisites.nix` runs these automatically in `preActivation` as root. If one fails offline or stalls on a license prompt, run it manually and re-switch:

```bash
xcode-select --install
sudo softwareupdate --install-rosetta --agree-to-license
# Once /Applications/Xcode.app is installed:
sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -license accept
sudo xcodebuild -runFirstLaunch
```

Note that `Xcode.app` is downloaded by `mas` on one switch and configured by `macos-prerequisites.nix` on the **next** switch.

### 10. `mas` / App Store app installation fails

`modules/darwin/brew-packages.nix` installs `Xcode`, `Apple Developer`, `TestFlight`, and `WhatsApp Messenger` via the Mac App Store. Open the App Store app, sign in with the Apple Account that owns those apps, and re-run the switch.

### 11. `nanobrew` / Homebrew activation issues

- `modules/darwin/nanobrew.nix` enables `autoMigrate = true` and `onActivation.cleanup = "uninstall"`. Removing a package from `modules/darwin/brew-packages.nix` uninstalls it on the next switch.
- `modules/darwin/homebrew.nix` sets `mutableTaps = false` and skips `brew bundle` whenever `nanobrew.enable = true`.
- If `nb` or `brew` fails on permissions or stale locks, verify ownership of `/opt/nanobrew` / `/opt/homebrew` and rerun with a stable network connection.

### 12. `stty` behaves unexpectedly on macOS

GNU `coreutils` installs a `stty` that can clash with macOS expectations. `home/shell/zsh.nix` symlinks `/bin/stty` to `~/.local/bin/stty` during activation—ensure `~/.local/bin` precedes Nix/coreutils in your `PATH`.

### 13. `co <TAB>` completes RCS options instead of `coffee`

Zsh's built-in `_rcs` completion also declares `#compdef co`. Restart your shell so `compdef _coffee co` in `config/zsh/.zshrc` runs after `compinit`.

### 14. Mole reports unpatched or empties Trash

Run `./scripts/patch-mole.sh` after installing or updating Mole (`coffee doctor` checks this). Also note `config/mole/whitelist` currently has no active entries, so `mo clean` (and `co clean --deep`) will empty the Trash unless you add protection via `mo clean --whitelist`.

### 15. `Operation not permitted` in Ghostty / Rex

Grant **Full Disk Access** to the terminal app (see [Section 7](#7-macos-permissions-terminal--desktop-apps)), then restart the terminal.

### 16. Slow or host-specific NixOS builds

- **`titan`**: uses `nix-cachyos-kernel`; if the binary cache misses, the first kernel build can take a long time.
- **`hades`**: uses `disko` and a static IP (`eno1`). Always confirm disk device paths and interface names before applying to new hardware.

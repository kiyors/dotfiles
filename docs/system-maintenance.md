# System Maintenance & `coffee` CLI

This document covers the local `coffee` maintenance utility (`crates/coffee`, installed on macOS as both `coffee` and `co` via `pkgs/coffee.nix`) and the `launchd` jobs configured in `modules/darwin/zombie-reaper.nix`.

> **Naming note:** this repository contains two separate projects named `coffee`:
>
> - `crates/coffee` (`pkgs.coffee`, symlinked to `co`): the local Rust maintenance CLI documented here.
> - `inputs.coffee` (`github:kiyors/coffee`): the dev-toolchain manager enabled in `home/lang/default.nix`.

`modules/darwin/zombie-reaper.nix` is imported unconditionally by `modules/darwin/default.nix` and defines two jobs:

- **User agent** `org.nixos.zombie-reaper` (`launchd.user.agents."zombie-reaper"`)
- **System daemon** `org.nixos.system-cleanup` (`launchd.daemons."system-cleanup"`)

`programs.nh.clean.enable` is disabled on Darwin in `home/cli/nh.nix` so it does not compete with `system-cleanup` and `determinateNixd`.

---

## 1. Orphan Reaper (`coffee reap-zombies`)

Despite the historical name, `reap-zombies` does not target Unix zombie processes. It finds stale, abandoned developer processes whose original parent exited and that were adopted by `launchd` (PID 1).

A process is eligible only when **all** of the following hold:

- it belongs to the same user as the `coffee` process;
- its executable is **not** under `/System/`, `/usr/`, `/sbin/`, or `/Library/Apple/` (`/bin/` is intentionally not excluded so script-based developer tools running via `/bin/sh` remain reachable);
- its name is not on the protected daemon list (`kernel_task`, `launchd`, `launchctl`, `loginwindow`, `WindowServer`, `SystemUIServer`, `Dock`, `Finder`, `securityd`, `sshd`, `sudo`, `mds`, `mds_stores`, `mdworker_shared`, `diskarbitrationd`, `opendirectoryd`, `cfprefsd`, `coreaudiod`, `coreaudiod_agent`, `powerd`, `hidd`);
- it is neither `coffee` itself nor one of its ancestors;
- its parent PID is `1`;
- its command line contains one of the target fragments (case-insensitive substring match); and
- its age is `>= --min-age` **and** either CPU usage is `>= --min-cpu` **or** memory usage is `>= --min-memory`.

A threshold of `0` disables that specific check instead of matching everything. `--min-cpu` and `--min-memory` cannot both be `0`.

Because matching is a substring test, prefer specific fragments such as `typescript/lib/tsc.js` and `node_modules/.bin/tsc` instead of bare `tsc`.

### Background agent policy

`org.nixos.zombie-reaper` runs every 30 minutes (`StartInterval = 1800`) and at load (`RunAtLoad = true`), with `ThrottleInterval = 600`, `ProcessType = "Background"`, `LowPriorityIO = true`, `Nice = 10`, and `AbandonProcessGroup = true`.

Exact invocation:

```sh
coffee reap-zombies \
  --quiet \
  --min-age 900 \
  --min-cpu 25 \
  --min-memory 1G \
  --grace-period 5 \
  -t jest-worker \
  -t typescript/lib/tsc.js \
  -t node_modules/.bin/tsc \
  -t esbuild \
  -t rust-analyzer
```

Matched processes receive `SIGTERM`, then `SIGKILL` after 5 seconds if still alive. Generic runtimes (`node`, `python`, `go`, `ruby`) are deliberately excluded.

### Manual usage

Interactive defaults are `--target jest-worker`, `--min-age 300`, `--min-cpu 10`, `--min-memory 0`, and `--grace-period 2`.

```sh
# Preview with interactive defaults
co reap-zombies --dry-run

# Preview with the exact background agent policy
co reap-zombies --dry-run \
  --min-age 900 --min-cpu 25 --min-memory 1G --grace-period 5 \
  -t jest-worker \
  -t typescript/lib/tsc.js \
  -t node_modules/.bin/tsc \
  -t esbuild \
  -t rust-analyzer

# Add a project-specific fragment
co reap-zombies --dry-run -t jest-worker -t my-project/dev-worker
```

Flags:

- `-t, --target <TEXT>` (alias `--targets`): repeatable command-line fragment to match
- `--min-age <SECONDS>`: minimum process age (must be `>= 1`)
- `--min-cpu <PERCENT>`: minimum CPU usage (`0` disables the CPU check)
- `--min-memory <SIZE>`: minimum memory usage, e.g. `512M`, `4G`, or bytes (`0` disables the memory check)
- `--grace-period <SECONDS>`: wait between `SIGTERM` and `SIGKILL`
- `--dry-run`: list candidates without sending signals
- `-q, --quiet`: suppress start, summary, and no-match output
- `--no-notify`: disable the macOS notification after reaping

---

## 2. System & Project Cleanup (`coffee system-cleanup` / `coffee clean`)

`clean` is an alias for `system-cleanup`.

### Scheduled daemon

Because Nix system generations are root-owned, `org.nixos.system-cleanup` runs as a `launchd` **system daemon** every Sunday at 04:00 (or on wake if asleep), with `ProcessType = "Background"`, `LowPriorityIO = true`, `Nice = 15`, `AbandonProcessGroup = true`, and an explicit `PATH` containing `nh`:

```sh
coffee system-cleanup \
  --quiet \
  --keep-generations 5 \
  --keep-since 14d \
  --no-notify
```

This keeps at least 5 generations and everything from the last 14 days, and passes `--no-gcroots --no-direnv` to `nh clean all` so project and `direnv` GC roots are preserved by default.

### Manual modes and flags

```sh
# Conservative default (keeps 5 gens / 14d and preserves GC roots)
co clean --dry-run
co clean

# Deep cleanup: nh clean all + mo clean + mo purge + dev caches +
# nb cleanup + brew cleanup + macOS DNS/QuickLook flush + /tmp + project clutter
co clean --deep --dry-run
co clean --deep

# Individual phases
co clean --purge-projects --dry-run   # mo purge (node_modules, target/, build/, dist/, ...)
co clean --clean-tmp --dry-run        # stale /tmp items
co clean --clean-clutter --dry-run    # loose project clutter (alias: --clean-files)
co clean --clean-gcroots --dry-run    # allow nh to prune project/direnv GC roots
co clean -d --dry-run                 # sudo nix-collect-garbage -d (drops rollback history!)
co clean --optimise                   # nh --optimise + sudo nix-store --optimise

# Full wipe: keeps only 1 current generation per profile (--keep-since 0h)
# and enables every phase (deep, purge, gcroots, clutter, /tmp, -d, optimise)
co clean --all --dry-run
co clean --all
```

Additional flags on `system-cleanup` / `clean`:

- `--keep-generations <N>` (default `5`; effective value under `--all` is `1`, never `0`, so the active generation and Nix binaries stay intact)
- `--keep-since <DURATION>` (default `14d`; effective value under `--all` is `0h`)
- `--tmp-min-age <SECONDS>` (default `86400` / 24h; `0` disables the age guard)
- `--no-stats` (omit the closing summary table; implied by `--quiet`)
- `--no-notify` (suppress macOS notification)
- `-q, --quiet` (suppresses routine output; errors still go to stderr)

### What `--deep` removes

When the base command plan succeeds, `--deep` runs:

1. `mo clean` (app, browser, and system caches — **also empties Trash unless protected by `~/.config/mole/whitelist`**)
2. `mo purge --yes` (unattended purge across `~/.config/mole/purge_paths`)
3. Global developer caches (each skipped if a matching process is running):
   - `~/.gradle/caches`, `~/.gradle/daemon` (`gradle`)
   - `~/Library/Developer/Xcode/DerivedData` (`xcodebuild`)
   - `~/Library/Developer/CoreSimulator/Caches` (`CoreSimulator`)
   - `~/.npm/_npx` (`npx`)
   - `~/.cache/pnpm/dlx` (`pnpm`)
   - `~/.cache/opencode`, `~/.local/share/opencode/tool-output` (`opencode`)
   - `~/.codex/.tmp` (`codex`)
   - `~/.claude/shell-snapshots` (`claude`)
   - `~/.t3/caches`, `~/.t3/scratch` (`t3`)
4. `nb cleanup` (nanobrew bottles, casks, cached API data, unused store entries; skipped if `nb` is absent)
5. `brew cleanup -s --prune=all` (Homebrew; `-n` in `--dry-run`; skipped if `brew` is absent)
6. macOS DNS (`dscacheutil`, `mDNSResponder`) and QuickLook (`qlmanage`) cache flush
7. Stale `/tmp` cleanup (`tmp::clean`)
8. Loose project clutter cleanup (`clutter::clean_with_roots`)

> **Safety notes:**
>
> - `--deep` and `--purge-projects` invoke `mo purge --yes`, which skips Mole's interactive 7-day protection prompt. Always preview with `--dry-run` first.
> - `config/mole/whitelist` currently has no active entries, so `mo clean` will empty the Trash unless you add protection via `mo clean --whitelist`.
> - `-d` / `--collect-garbage` deletes every old Nix generation system-wide, removing rollback history.

### Standalone `/tmp` and project clutter commands

```sh
# Stale /tmp cleanup (default --min-age 86400s / 24h)
co clean-tmp --dry-run
co clean-tmp
co clean-tmp --min-age 0

# Loose project clutter across ~/.config/mole/purge_paths (or -p/--paths)
# Alias: clean-files
co clean-clutter --dry-run
co clean-clutter -p ~/workspace -p ~/personal/projects
```

- **`clean-tmp`** removes only known abandoned entries (`nix-develop-*`, `nix-shell.*`, `chromalayer-vectors-*`, `dbg.rs`, `msg.txt`) older than `--min-age`, and never touches protected entries (`tmux-*`, `aerospace*`, `zsh-fzf-tab*`, `.com.apple*`, `zombie-reaper*`, `system-cleanup*`, `coffee*`, `*.sock`, `powerlog`).
- **`clean-clutter`** removes `*.tsbuildinfo`, `*.pyc`, `*.pyo`, `.DS_Store`, `npm-debug.log*`, `yarn-error.log*`, `yarn-debug.log*`, `pnpm-debug.log*`, `vite.log*`, and Nix `result` / `result-*` symlinks pointing into `/nix/store`, while pruning heavy directories (`.git`, `node_modules`, `target`, `dist`, `build`, `.venv`, `.next`, `.cargo`, etc.).

---

## 3. Disk Usage (`coffee space`)

`coffee space` reports writable volume free space and the largest directories (defaulting to home, caches, and the Nix store):

```sh
co space --top 8
co space ~/workspace ~/personal
```

`--top` caps the entire table (default `20`), not each scanned root.

`coffee clean` also prints a closing summary table combining byte counts for items `coffee` deleted directly (`/tmp`, project clutter, dev caches) with a measured before/after total free-space delta covering `nh`, `mo`, `nb`, and `brew`. In `--dry-run`, the total row is omitted.

---

## 4. Diagnostics (`coffee doctor`)

`coffee doctor` is read-only and reports:

- `coffee` version, OS, architecture, and system uptime;
- free space on writable volumes (warns below `10%` or `20.0 GiB` free);
- availability and versions of `nix`, `nh`, `mo`, `brew`, and `launchctl`;
- Mole configuration: whitelist entry count, `purge_paths` roots, and whether `./scripts/patch-mole.sh` patches are applied (for pnpm/monorepo detection and expanded language purge targets);
- stale `/tmp` items and how many exceed the 24h `--min-age`;
- whether `org.nixos.zombie-reaper` and `org.nixos.system-cleanup` plists exist and are registered with `launchd` (a `waiting` `StartInterval` job is treated as healthy).

Flags:

- `--reap-candidates`: also list processes matching `ReapArgs::background_agent_policy()` (the exact thresholds used by `org.nixos.zombie-reaper`, cross-checked against `modules/darwin/zombie-reaper.nix` by `cargo test`)
- `--strict`: exit non-zero on any warning or failure
- `-q, --quiet`: print only warnings and failures

---

## 5. Updating Custom Nix Packages (`coffee up`)

`coffee up` checks upstream GitHub releases for self-maintained derivations in `pkgs/` and `overlays/` (skipping local workspace packages like `coffee` and `gitprompt`) and updates versions and hashes in place.

```sh
# Check all packages and overlays without writing changes
co up --dry-run

# Update specific targets without prompting, then test-build them
co up zuse leaf -y --build

# Restrict scope
co up --pkgs-only --active-only
co up --overlays-only
```

Flags: `--repo <PATH>`, `--pkgs-only`, `--overlays-only`, `--active-only`, `--build`, `-y/--yes`, `--dry-run`, `-q/--quiet`.

---

## 6. Verification & Logs

Run the end-to-end reaper verifier after editing `modules/darwin/zombie-reaper.nix` or rebuilding:

```sh
./scripts/verify-reaper.sh
```

It confirms that `org.nixos.zombie-reaper`:

1. is registered with `launchd` and exits cleanly;
2. receives every intended flag (catching bare newlines in launchd's `sh -c` command string, which previously dropped flags and fell back to clap defaults);
3. honors `--quiet` on the exact store binary referenced by the plist;
4. is keeping up with its 30-minute run interval; and
5. has an empty `/tmp/zombie-reaper.err`.

Rust unit tests in `crates/coffee/src/cli.rs` also enforce this on every Nix build:

- `background_policy_matches_the_launchd_agent` compares `ReapArgs::background_agent_policy()` against `modules/darwin/zombie-reaper.nix`.
- `every_agent_flag_survives_the_shell_invocation` replays the command block through `/bin/sh`.

### Inspecting jobs and logs

```sh
launchctl print "gui/$(id -u)/org.nixos.zombie-reaper"
launchctl print "system/org.nixos.system-cleanup"

# Force a manual run (blocks up to ThrottleInterval / 600s)
launchctl kickstart "gui/$(id -u)/org.nixos.zombie-reaper"
```

Log files:

- `/tmp/zombie-reaper.out` and `/tmp/zombie-reaper.err`
- `/tmp/system-cleanup.out` and `/tmp/system-cleanup.err`

Because both scheduled jobs run with `--quiet`, stdout stays quiet on normal no-op runs and stderr should remain empty.

---

## 7. Shell Completion & `co` Shortcut

`pkgs/coffee.nix` installs `co` as a symlink to `coffee` (`$out/bin/co -> $out/bin/coffee`) and generates `bash`, `zsh`, and `fish` completions for both names at build time.

```sh
coffee <TAB>   # reap-zombies  system-cleanup  clean  clean-tmp  clean-clutter  doctor  space  up  generate-completion
co clean <TAB> # --deep  --purge-projects  --clean-tmp  --clean-clutter  --clean-gcroots  -d  --optimise  --all  --dry-run ...
```

Because Zsh's built-in RCS completion also binds `#compdef co`, `config/zsh/.zshrc` explicitly mirrors Nix profile `share/zsh/site-functions` onto `fpath` before `compinit` and re-binds `co` to `_coffee` afterward.

---

## Expected Impact

- `reap-zombies` helps responsiveness, thermals, and battery life when orphaned developer workers spin on CPU or leak memory.
- Scheduled `system-cleanup` keeps disk usage bounded while preserving rollback safety.
- `--deep` and `--all` are occasional disk-recovery tools, not routine maintenance; warm caches improve startup and rebuild times.

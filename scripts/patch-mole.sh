#!/usr/bin/env bash
# Patch Mole (mo purge) to properly recognize and clean node_modules and modern project targets:
# 1. Prunes .pnpm and internal metadata when checking for local modifications
#    (otherwise pnpm's .pnpm/lock.yaml timestamp triggers false-positive protection).
# 2. Searches parent directories for lockfiles so monorepo subpackages (e.g. apps/web)
#    are recognized instead of being rejected as unprotected.
# 3. Supports modern package managers (Bun, Yarn Berry, pnpm workspaces).
# 4. Expands MOLE_PURGE_TARGETS to support out, .vite, .cache, cmake-build-*, _build, .bloop, .metals.

set -euo pipefail

MOLE_BIN="$(command -v mo 2>/dev/null || command -v mole 2>/dev/null || echo "")"
if [[ -z "$MOLE_BIN" ]]; then
    echo "Mole ('mo') not found in PATH." >&2
    exit 0
fi

# Resolve physical path to libexec
RESOLVED_BIN="$(readlink -f "$MOLE_BIN" 2>/dev/null || realpath "$MOLE_BIN" 2>/dev/null || echo "$MOLE_BIN")"
MOLE_DIR="$(cd "$(dirname "$RESOLVED_BIN")/.." 2>/dev/null && pwd -P)"
PROJECT_SH="$MOLE_DIR/libexec/lib/clean/project.sh"
PURGE_SHARED_SH="$MOLE_DIR/libexec/lib/clean/purge_shared.sh"

if [[ ! -f "$PROJECT_SH" ]]; then
    # Fallback to nanobrew / Homebrew Cellar search
    PROJECT_SH="$(find /opt/nanobrew/prefix/Cellar/mole /opt/homebrew/Cellar/mole -name "project.sh" -path "*/lib/clean/project.sh" 2>/dev/null | sort -V | tail -n 1 || true)"
    if [[ -n "$PROJECT_SH" ]]; then
        PURGE_SHARED_SH="$(dirname "$PROJECT_SH")/purge_shared.sh"
    fi
fi

if [[ -z "$PROJECT_SH" || ! -f "$PROJECT_SH" ]]; then
    echo "Could not locate Mole's project.sh." >&2
    exit 1
fi

# 1. Patch project.sh (node_modules + monorepos + pnpm/bun/yarn)
if grep -q "Search for lockfile in project or ancestor directories" "$PROJECT_SH"; then
    echo "Mole project.sh at $PROJECT_SH is already patched."
else
    python3 - <<EOF
import sys

with open("$PROJECT_SH", "r") as f:
    content = f.read()

target = """purge_node_modules_is_protected() {
    local path="\$1" deadline="\${2:-}" project marker="" pair lock record
    local evidence probe_timeout rc=0
    path=\$(cd "\$path" 2> /dev/null && /bin/pwd -P) || return 2
    project="\${path%/*}"
    [[ -f "\$project/package.json" && -r "\$project/package.json" && ! -L "\$project/package.json" ]] || return 0
    for pair in 'package-lock.json:.package-lock.json' 'npm-shrinkwrap.json:.package-lock.json' 'pnpm-lock.yaml:.modules.yaml' 'yarn.lock:.yarn-integrity' 'yarn.lock:.yarn-state.yml'; do
        lock="\${pair%%:*}"
        record="\${pair#*:}"
        if [[ -f "\$project/\$lock" && -r "\$project/\$lock" && ! -L "\$project/\$lock" &&
            -f "\$path/\$record" && -r "\$path/\$record" && ! -L "\$path/\$record" ]]; then
            marker="\$path/\$record"
            break
        fi
    done
    [[ -n "\$marker" ]] || return 0
    probe_timeout=\$(_mole_timeout_with_deadline "\$MOLE_TIMEOUT_HINT_SCAN_SEC" "\$deadline") || return 2
    evidence=\$(run_with_timeout "\$probe_timeout" /usr/bin/find "\$path" \\
        -type d -path "\$path/.cache" -prune -o -type f -newer "\$marker" -print -quit 2> /dev/null) || rc=\$?
    [[ \$rc -le 128 ]] || return "\$rc"
    [[ \$rc -eq 0 ]] || return 2
    [[ -z "\$evidence" ]] || return 0
    purge_node_project_running "\$project" "\$deadline"
}"""

replacement = """purge_node_modules_is_protected() {
    local path="\$1" deadline="\${2:-}" project marker="" pair lock record
    local evidence probe_timeout rc=0
    path=\$(cd "\$path" 2> /dev/null && /bin/pwd -P) || return 2
    project="\${path%/*}"
    [[ -f "\$project/package.json" && -r "\$project/package.json" && ! -L "\$project/package.json" ]] || return 0

    # Search for lockfile in project or ancestor directories (supporting monorepos & modern package managers)
    local lockfile=""
    local check_dir="\$project"
    while [[ -n "\$check_dir" && "\$check_dir" != "/" && "\$check_dir" != "\$HOME" ]]; do
        for l in pnpm-lock.yaml package-lock.json npm-shrinkwrap.json yarn.lock bun.lock bun.lockb; do
            if [[ -f "\$check_dir/\$l" && -r "\$check_dir/\$l" && ! -L "\$check_dir/\$l" ]]; then
                lockfile="\$check_dir/\$l"
                break 2
            fi
        done
        check_dir="\${check_dir%/*}"
    done
    [[ -n "\$lockfile" ]] || return 0

    for pair in 'package-lock.json:.package-lock.json' 'npm-shrinkwrap.json:.package-lock.json' 'pnpm-lock.yaml:.modules.yaml' 'yarn.lock:.yarn-integrity' 'yarn.lock:.yarn-state.yml'; do
        lock="\${pair%%:*}"
        record="\${pair#*:}"
        if [[ -f "\$path/\$record" && -r "\$path/\$record" && ! -L "\$path/\$record" ]]; then
            marker="\$path/\$record"
            break
        fi
    done

    # If an install record exists, ensure no package files have been locally edited since install.
    # Prune caches, pnpm internal metadata, bundler/framework caches, and dotfiles/dirs.
    if [[ -n "\$marker" ]]; then
        probe_timeout=\$(_mole_timeout_with_deadline "\$MOLE_TIMEOUT_HINT_SCAN_SEC" "\$deadline") || return 2
        evidence=\$(run_with_timeout "\$probe_timeout" /usr/bin/find "\$path" \\
            \\( -type d \\( -name .cache -o -name .pnpm -o -name .vite -o -name .astro -o -name .next -o -name ".*" \\) -o -name ".*" \\) -prune \\
            -o -type f -newer "\$marker" -print -quit 2> /dev/null) || rc=\$?
        [[ \$rc -le 128 ]] || return "\$rc"
        [[ \$rc -eq 0 ]] || return 2
        [[ -z "\$evidence" ]] || return 0
    fi

    purge_node_project_running "\$project" "\$deadline"
}"""

if target in content:
    with open("$PROJECT_SH.orig", "w") as f_orig:
        f_orig.write(content)
    new_content = content.replace(target, replacement, 1)
    with open("$PROJECT_SH", "w") as f:
        f.write(new_content)
    print("Successfully patched Mole at $PROJECT_SH")
else:
    print("Target block not matched in $PROJECT_SH (may have changed upstream).", file=sys.stderr)
    exit(1)
EOF
fi

# 2. Patch purge_shared.sh (expanded MOLE_PURGE_TARGETS)
if [[ -f "$PURGE_SHARED_SH" ]]; then
    if grep -q '"cmake-build-debug"' "$PURGE_SHARED_SH"; then
        echo "Mole purge_shared.sh at $PURGE_SHARED_SH is already patched with expanded targets."
    else
        python3 - <<EOF
import sys

with open("$PURGE_SHARED_SH", "r") as f:
    content = f.read()

target = """    ".cxx"              # React Native Android NDK build cache
    ".expo"             # Expo
    ".build"            # Swift Package Manager
)"""

replacement = """    ".cxx"              # React Native Android NDK build cache
    ".expo"             # Expo
    ".build"            # Swift Package Manager
    "out"               # Next.js export / TS / compiler output
    ".vite"             # Vite local cache
    ".cache"            # Root-level tool cache (ESLint, Prettier, Babel)
    "cmake-build-debug" # CMake build directory
    "cmake-build-release" # CMake build directory
    "_build"            # Elixir / Erlang
    ".bloop"            # Scala Bloop
    ".metals"           # Scala Metals
)"""

if target in content:
    with open("$PURGE_SHARED_SH.orig", "w") as f_orig:
        f_orig.write(content)
    new_content = content.replace(target, replacement, 1)
    with open("$PURGE_SHARED_SH", "w") as f:
        f.write(new_content)
    print("Successfully patched Mole at $PURGE_SHARED_SH with expanded targets")
else:
    print("Target block not matched in $PURGE_SHARED_SH (may have changed upstream).", file=sys.stderr)
    exit(1)
EOF
    fi
fi

# 3. Ensure agent worktree paths are configured in ~/.config/mole/purge_paths
PURGE_PATHS_FILE="$HOME/.config/mole/purge_paths"
mkdir -p "$(dirname "$PURGE_PATHS_FILE")"
touch "$PURGE_PATHS_FILE"

for p in "~/workspace" "~/personal/projects" "~/.t3/worktrees" "~/.local/share/opencode/repos"; do
    if ! grep -q "^$p" "$PURGE_PATHS_FILE"; then
        echo "$p" >> "$PURGE_PATHS_FILE"
        echo "Added $p to $PURGE_PATHS_FILE"
    fi
done


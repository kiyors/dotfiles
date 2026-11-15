//! Cleanup of loose project build clutter across repositories.
//!
//! While `mo purge` targets large artifact directories (`node_modules/`, `target/`),
//! builds and developer tools also scatter loose incremental cache files,
//! macOS directory metadata, and debug logs across project trees.
//!
//! This module scans configured project roots and removes:
//! - `*.tsbuildinfo` (TypeScript incremental build caches)
//! - `*.pyc`, `*.pyo` (compiled Python bytecode)
//! - `.DS_Store` (macOS folder metadata files in repos)
//! - `npm-debug.log*`, `yarn-error.log*`, `pnpm-debug.log*`, `vite.log*` (stale debug logs)
//! - `result`, `result-*` (Nix store build symlinks)

use crate::ui::{self, Printer};
use std::path::{Path, PathBuf};

/// Directories to skip immediately without descending into their subtrees.
///
/// Pruning heavy directories that `mo purge` already manages keeps project
/// scans fast (sub-second rather than minutes).
pub fn is_skippable_dir(name: &str) -> bool {
    matches!(
        name,
        ".git"
            | ".hg"
            | ".svn"
            | "node_modules"
            | "target"
            | "dist"
            | "build"
            | "out"
            | "venv"
            | ".venv"
            | ".next"
            | ".nuxt"
            | ".output"
            | ".turbo"
            | ".cargo"
            | ".cache"
            | ".gradle"
            | "DerivedData"
            | "Pods"
            | ".cxx"
            | ".expo"
            | ".build"
            | "cmake-build-debug"
            | "cmake-build-release"
            | "_build"
            | ".zig-cache"
            | "zig-out"
    )
}

/// Whether a filename represents disposable project clutter.
pub fn is_clutter_file(name: &str) -> bool {
    if name == ".DS_Store" {
        return true;
    }
    let path = Path::new(name);
    if path.extension().is_some_and(|ext| {
        ext.eq_ignore_ascii_case("tsbuildinfo")
            || ext.eq_ignore_ascii_case("pyc")
            || ext.eq_ignore_ascii_case("pyo")
    }) {
        return true;
    }
    if (name.starts_with("npm-debug.log")
        || name.starts_with("yarn-error.log")
        || name.starts_with("yarn-debug.log")
        || name.starts_with("pnpm-debug.log")
        || name.starts_with("vite.log"))
        && (path
            .extension()
            .is_some_and(|ext| ext.eq_ignore_ascii_case("log"))
            || name.contains(".log."))
    {
        return true;
    }
    false
}

/// Whether a symlink is a Nix build output pointing to `/nix/store`.
pub fn is_clutter_symlink(path: &Path) -> bool {
    let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
        return false;
    };
    if name == "result" || name.starts_with("result-") {
        return std::fs::read_link(path).is_ok_and(|target| {
            let target_str = target.to_string_lossy();
            target_str.starts_with("/nix/store") || target_str.contains("/nix/store")
        });
    }
    false
}

/// Discover project roots to scan.
///
/// Follows Mole's `~/.config/mole/purge_paths` configuration if present,
/// falling back to standard development directories under `$HOME`.
pub fn project_roots() -> Vec<PathBuf> {
    let Ok(home) = std::env::var("HOME") else {
        return Vec::new();
    };
    let home_path = Path::new(&home);

    let config_path = home_path.join(".config/mole/purge_paths");
    if let Ok(content) = std::fs::read_to_string(&config_path) {
        let roots: Vec<PathBuf> = content
            .lines()
            .map(str::trim)
            .filter(|line| !line.is_empty() && !line.starts_with('#'))
            .map(|line| {
                if let Some(stripped) = line.strip_prefix("~/") {
                    home_path.join(stripped)
                } else {
                    PathBuf::from(line)
                }
            })
            .filter(|path| path.is_dir())
            .collect();
        if !roots.is_empty() {
            return roots;
        }
    }

    let defaults = [
        "workspace",
        "personal/projects",
        ".t3/worktrees",
        ".local/share/opencode/repos",
        "dev",
        "Projects",
        "GitHub",
        "Code",
        "Development",
        "Developer",
    ];

    defaults
        .iter()
        .map(|rel| home_path.join(rel))
        .filter(|path| path.is_dir())
        .collect()
}

/// Recursively find all clutter items under `dir`.
pub fn scan_dir(dir: &Path, results: &mut Vec<PathBuf>) {
    let Ok(entries) = std::fs::read_dir(dir) else {
        return;
    };

    for entry in entries.flatten() {
        let path = entry.path();
        let Ok(file_type) = entry.file_type() else {
            continue;
        };

        if file_type.is_symlink() {
            if is_clutter_symlink(&path) {
                results.push(path);
            }
        } else if file_type.is_dir() {
            let name = entry.file_name();
            let name_str = name.to_string_lossy();
            if !is_skippable_dir(&name_str) {
                scan_dir(&path, results);
            }
        } else if file_type.is_file() {
            let name = entry.file_name();
            let name_str = name.to_string_lossy();
            if is_clutter_file(&name_str) {
                results.push(path);
            }
        }
    }
}

/// Outcome of a clutter cleanup run.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct ClutterStats {
    pub removed: usize,
    pub skipped: usize,
    pub bytes: u64,
}

impl ClutterStats {
    pub fn accounted(&self) -> usize {
        self.removed + self.skipped
    }
}

/// Clean clutter files from `roots` (or default project roots if empty).
pub fn clean_with_roots(dry_run: bool, quiet: bool, roots: &[PathBuf]) -> ClutterStats {
    let out = Printer::quiet(quiet);
    let mut stats = ClutterStats::default();

    let target_roots: Vec<PathBuf> = if roots.is_empty() {
        project_roots()
    } else {
        roots.to_vec()
    };

    let mut clutter_paths = Vec::new();
    for root in &target_roots {
        scan_dir(root, &mut clutter_paths);
    }
    clutter_paths.sort();

    if clutter_paths.is_empty() {
        return stats;
    }

    out.heading(if dry_run {
        "🧹 Previewing project clutter cleanup..."
    } else {
        "🧹 Cleaning project clutter..."
    });

    for path in clutter_paths {
        let size = std::fs::symlink_metadata(&path).map_or(0, |m| m.len());

        if dry_run {
            out.dry_run(format!(
                "Would remove {} ({})",
                path.display(),
                ui::human_bytes(size)
            ));
            stats.skipped += 1;
            stats.bytes += size;
            continue;
        }

        let remove_res = if path.is_symlink() || path.is_file() {
            std::fs::remove_file(&path)
        } else {
            std::fs::remove_dir_all(&path)
        };

        match remove_res {
            Ok(()) => {
                out.ok(format!(
                    "Removed {} ({})",
                    path.display(),
                    ui::human_bytes(size)
                ));
                stats.removed += 1;
                stats.bytes += size;
            }
            Err(e) => {
                out.failure(format!("Failed to remove {}: {e}", path.display()));
            }
        }
    }

    stats
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ds_store_is_clutter() {
        assert!(is_clutter_file(".DS_Store"));
        assert!(!is_clutter_file(".DS_Store.bak"));
    }

    #[test]
    fn tsbuildinfo_is_clutter() {
        assert!(is_clutter_file("tsconfig.tsbuildinfo"));
        assert!(is_clutter_file("build.tsbuildinfo"));
        assert!(!is_clutter_file("tsconfig.json"));
    }

    #[test]
    fn python_bytecode_is_clutter() {
        assert!(is_clutter_file("module.cpython-312.pyc"));
        assert!(is_clutter_file("module.pyo"));
        assert!(!is_clutter_file("module.py"));
    }

    #[test]
    fn debug_logs_are_clutter() {
        assert!(is_clutter_file("npm-debug.log"));
        assert!(is_clutter_file("yarn-error.log"));
        assert!(is_clutter_file("pnpm-debug.log.12345"));
        assert!(!is_clutter_file("application.log"));
        assert!(!is_clutter_file("changelog.md"));
    }

    #[test]
    fn heavy_and_vcs_directories_are_skipped() {
        assert!(is_skippable_dir(".git"));
        assert!(is_skippable_dir("node_modules"));
        assert!(is_skippable_dir("target"));
        assert!(is_skippable_dir("dist"));
        assert!(is_skippable_dir("out"));
        assert!(is_skippable_dir(".cache"));
        assert!(!is_skippable_dir("src"));
        assert!(!is_skippable_dir("apps"));
        assert!(!is_skippable_dir("packages"));
    }

    #[test]
    fn scan_finds_clutter_and_skips_pruned_dirs() {
        let temp = std::env::temp_dir().join(format!("coffee_clutter_test_{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&temp);
        std::fs::create_dir_all(temp.join("src")).unwrap();
        std::fs::create_dir_all(temp.join("node_modules")).unwrap();

        std::fs::write(temp.join("src/.DS_Store"), "").unwrap();
        std::fs::write(temp.join("src/tsconfig.tsbuildinfo"), "cache").unwrap();
        std::fs::write(temp.join("src/main.rs"), "fn main() {}").unwrap();
        std::fs::write(temp.join("node_modules/.DS_Store"), "").unwrap();

        let mut found = Vec::new();
        scan_dir(&temp, &mut found);

        assert_eq!(found.len(), 2);
        assert!(found.iter().any(|p| p.ends_with(".DS_Store")));
        assert!(found.iter().any(|p| p.ends_with("tsconfig.tsbuildinfo")));
        assert!(!found.iter().any(|p| p.ends_with("main.rs")));

        let _ = std::fs::remove_dir_all(&temp);
    }
}

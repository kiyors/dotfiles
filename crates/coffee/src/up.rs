//! `coffee up` — update self-maintained Nix packages (`pkgs/`) and overlays (`overlays/`).
//!
//! Discovers upstream GitHub releases for derivations in `pkgs/*.nix` and
//! `overlays/*.nix`, updates `version` and source/dependency hashes, and leaves
//! local workspace packages (such as `coffee` and `gitprompt`) alone.
//!
//! Two update strategies cover everything in this repository:
//! - **`fetchurl` derivations** (`zuse.nix`, `tinycast.nix`): resolves the
//!   latest GitHub release tag, maps each release asset's SHA-256 digest (or
//!   falls back to `nix store prefetch-file --json`), and rewrites `version`
//!   plus every `sha256`/`hash` literal in place.
//! - **`fetchFromGitHub` + FOD derivations** (`overlays/rayburst.nix`, Rust/Go/
//!   Node/pnpm packages): writes `version` and temporary fake hashes under a
//!   rollback guard, then asks `nix build` for each fixed-output derivation's
//!   (`src`, `cargoDeps`, `pnpmDeps`, `goModules`, `npmDeps`, `yarnOfflineCache`)
//!   real hash in dependency order.

use crate::cli::UpArgs;
use crate::cmd;
use crate::json::{self, JsonValue};
use crate::tool;
use crate::ui::{self, Align, Printer};
use colored::Colorize;
use std::cmp::Ordering;
use std::collections::HashSet;
use std::io::{BufRead as _, IsTerminal as _, Write as _};
use std::path::{Path, PathBuf};

const FAKE_SRI_HASH: &str = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";

/// Which repository directory a `.nix` file lives under.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Section {
    Packages,
    Overlays,
}

impl Section {
    fn dir_name(self) -> &'static str {
        match self {
            Section::Packages => "pkgs",
            Section::Overlays => "overlays",
        }
    }

    fn label(self) -> &'static str {
        match self {
            Section::Packages => "pkgs",
            Section::Overlays => "overlay",
        }
    }
}

/// Fixed-output derivation attributes resolved iteratively via `nix build`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
enum FodAttr {
    Src,
    CargoDeps,
    PnpmDeps,
    GoModules,
    NpmDeps,
    YarnOfflineCache,
}

impl FodAttr {
    fn nix_attr(self) -> &'static str {
        match self {
            FodAttr::Src => "src",
            FodAttr::CargoDeps => "cargoDeps",
            FodAttr::PnpmDeps => "pnpmDeps",
            FodAttr::GoModules => "goModules",
            FodAttr::NpmDeps => "npmDeps",
            FodAttr::YarnOfflineCache => "yarnOfflineCache",
        }
    }
}

/// Byte offset range `(start, end)` inside a `.nix` file's string content.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
struct Span {
    start: usize,
    end: usize,
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct UrlHashEntry {
    url_template: String,
    hash_span: Span,
    current_hash: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct FodEntry {
    kind: FodAttr,
    hash_span: Span,
    current_hash: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct GitHubSource {
    owner: String,
    repo: String,
    tag_template: Option<String>,
    hash_span: Span,
    current_hash: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
enum SourceKind {
    Local,
    FetchUrl {
        owner: String,
        repo: String,
        tag_prefix: String,
        entries: Vec<UrlHashEntry>,
    },
    FetchFromGitHub {
        github: GitHubSource,
        extra_fods: Vec<FodEntry>,
    },
}

#[derive(Debug, Clone)]
struct NixPackageSpec {
    section: Section,
    stem: String,
    pname: String,
    path: PathBuf,
    active: bool,
    version: Option<String>,
    version_span: Option<Span>,
    source: SourceKind,
}

#[derive(Debug, Clone)]
struct ReleaseAsset {
    name: String,
    download_url: String,
    sha256_hex: Option<String>,
}

#[derive(Debug, Clone)]
struct UpstreamRelease {
    tag_name: String,
    assets: Vec<ReleaseAsset>,
}

#[derive(Debug, Clone)]
enum Outcome {
    UpToDate { version: String },
    Updated { from: String, to: String },
    WouldUpdate { from: String, to: String },
    SkippedByUser { from: String, to: String },
    SkippedLocal,
    Failed(String),
}

#[derive(Debug, Clone)]
struct UpdateCandidate {
    spec: NixPackageSpec,
    current_version: String,
    latest_version: String,
    version_span: Span,
    release: UpstreamRelease,
}

#[derive(Debug, Clone)]
struct PackageResult {
    section: Section,
    name: String,
    active: bool,
    outcome: Outcome,
}

/// Restores a modified `.nix` file if an update fails before completion.
struct FileRollback {
    path: PathBuf,
    original: String,
    committed: bool,
}

impl FileRollback {
    fn capture(path: &Path) -> Result<Self, String> {
        let original = std::fs::read_to_string(path)
            .map_err(|err| format!("failed to read {}: {err}", path.display()))?;
        Ok(Self {
            path: path.to_path_buf(),
            original,
            committed: false,
        })
    }

    fn commit(&mut self) {
        self.committed = true;
    }
}

impl Drop for FileRollback {
    fn drop(&mut self) {
        if !self.committed {
            let _ = std::fs::write(&self.path, &self.original);
        }
    }
}

pub fn run(args: &UpArgs) -> bool {
    let out = Printer::quiet(args.quiet);

    let repo_root = match find_repo_root(args.repo.as_deref()) {
        Ok(root) => root,
        Err(err) => {
            out.fatal(err);
            return false;
        }
    };

    let specs = match discover_packages(&repo_root, args) {
        Ok(specs) => specs,
        Err(err) => {
            out.fatal(err);
            return false;
        }
    };

    if specs.is_empty() {
        out.warn("No matching packages or overlays found.");
        return true;
    }

    if !args.dry_run && tool::which("nix").is_none() {
        out.fatal("`nix` is not on PATH — required to compute or verify hashes.");
        return false;
    }

    out.heading(if args.dry_run {
        "☕ coffee up (dry run)"
    } else {
        "☕ coffee up"
    });
    out.note(format!("Repository: {}", repo_root.display()));

    let mut results: Vec<Option<PackageResult>> = vec![None; specs.len()];
    let mut candidates: Vec<(usize, UpdateCandidate)> = Vec::new();

    for (idx, spec) in specs.iter().enumerate() {
        match check_package(spec, &out) {
            CheckStatus::SkippedLocal => {
                results[idx] = Some(PackageResult {
                    section: spec.section,
                    name: spec.stem.clone(),
                    active: spec.active,
                    outcome: Outcome::SkippedLocal,
                });
            }
            CheckStatus::UpToDate { version } => {
                out.ok(format!(
                    "{} [{}] is up to date ({version})",
                    spec.stem,
                    spec.section.label()
                ));
                results[idx] = Some(PackageResult {
                    section: spec.section,
                    name: spec.stem.clone(),
                    active: spec.active,
                    outcome: Outcome::UpToDate { version },
                });
            }
            CheckStatus::Outdated(candidate) => {
                candidates.push((idx, *candidate));
            }
            CheckStatus::Failed(err) => {
                out.failure(format!("{} [{}]: {err}", spec.stem, spec.section.label()));
                results[idx] = Some(PackageResult {
                    section: spec.section,
                    name: spec.stem.clone(),
                    active: spec.active,
                    outcome: Outcome::Failed(err),
                });
            }
        }
    }

    if args.dry_run {
        for (idx, cand) in candidates {
            out.dry_run(format!(
                "{} [{}]: {} -> {}",
                cand.spec.stem,
                cand.spec.section.label(),
                cand.current_version,
                cand.latest_version
            ));
            results[idx] = Some(PackageResult {
                section: cand.spec.section,
                name: cand.spec.stem,
                active: cand.spec.active,
                outcome: Outcome::WouldUpdate {
                    from: cand.current_version,
                    to: cand.latest_version,
                },
            });
        }
    } else if !candidates.is_empty() {
        let selected_positions: HashSet<usize> = if args.yes {
            (0..candidates.len()).collect()
        } else if args.quiet {
            out.fatal("cannot prompt for package selection in --quiet mode without `--yes`");
            return false;
        } else if !std::io::stdin().is_terminal() || !std::io::stdout().is_terminal() {
            out.fatal(
                "cannot prompt on a non-interactive terminal (pass `--yes` to apply updates)",
            );
            return false;
        } else {
            let items: Vec<&UpdateCandidate> = candidates.iter().map(|(_, c)| c).collect();
            match prompt_selection(&items, &out) {
                Ok(chosen) => chosen.into_iter().collect(),
                Err(err) => {
                    out.fatal(err);
                    return false;
                }
            }
        };

        for (pos, (idx, cand)) in candidates.into_iter().enumerate() {
            if !selected_positions.contains(&pos) {
                out.note(format!(
                    "  Skipped {} [{}] ({} -> {})",
                    cand.spec.stem,
                    cand.spec.section.label(),
                    cand.current_version,
                    cand.latest_version
                ));
                results[idx] = Some(PackageResult {
                    section: cand.spec.section,
                    name: cand.spec.stem,
                    active: cand.spec.active,
                    outcome: Outcome::SkippedByUser {
                        from: cand.current_version,
                        to: cand.latest_version,
                    },
                });
                continue;
            }

            let outcome = apply_update(&repo_root, &cand, args, &out);
            if let Outcome::Failed(ref err) = outcome {
                out.failure(format!(
                    "{} [{}]: {err}",
                    cand.spec.stem,
                    cand.spec.section.label()
                ));
            }
            results[idx] = Some(PackageResult {
                section: cand.spec.section,
                name: cand.spec.stem,
                active: cand.spec.active,
                outcome,
            });
        }
    }

    let final_results: Vec<PackageResult> = results.into_iter().flatten().collect();
    print_summary(&final_results, &out);

    !final_results
        .iter()
        .any(|r| matches!(r.outcome, Outcome::Failed(_)))
}

fn find_repo_root(explicit: Option<&Path>) -> Result<PathBuf, String> {
    if let Some(path) = explicit {
        if is_dotfiles_root(path) {
            return Ok(path.to_path_buf());
        }
        return Err(format!(
            "{} does not contain `pkgs/` or `overlays/`",
            path.display()
        ));
    }

    if let Ok(env_dir) = std::env::var("DOTFILES_DIR") {
        let path = PathBuf::from(env_dir);
        if is_dotfiles_root(&path) {
            return Ok(path);
        }
    }

    if let Ok(cwd) = std::env::current_dir() {
        for ancestor in cwd.ancestors() {
            if ancestor.join("flake.nix").is_file() && is_dotfiles_root(ancestor) {
                return Ok(ancestor.to_path_buf());
            }
        }
    }

    if let Ok(home) = std::env::var("HOME") {
        let path = PathBuf::from(home).join("dotfiles");
        if is_dotfiles_root(&path) {
            return Ok(path);
        }
    }

    Err(
        "could not locate the dotfiles repository (pass `--repo <PATH>` or set `DOTFILES_DIR`)"
            .to_string(),
    )
}

fn is_dotfiles_root(path: &Path) -> bool {
    path.join("pkgs").is_dir() || path.join("overlays").is_dir()
}

fn discover_packages(repo_root: &Path, args: &UpArgs) -> Result<Vec<NixPackageSpec>, String> {
    let mut all_specs = Vec::new();

    if !args.overlays_only {
        collect_section(repo_root, Section::Packages, &mut all_specs)?;
    }
    if !args.pkgs_only {
        collect_section(repo_root, Section::Overlays, &mut all_specs)?;
    }

    if args.active_only {
        all_specs.retain(|spec| spec.active);
    }

    if args.targets.is_empty() {
        return Ok(all_specs);
    }

    let mut matched = Vec::new();
    let mut unmatched = Vec::new();

    for query in &args.targets {
        let q = query.trim().trim_end_matches(".nix").to_ascii_lowercase();
        let mut found = false;
        for spec in &all_specs {
            let qualified =
                format!("{}/{}", spec.section.dir_name(), spec.stem).to_ascii_lowercase();
            let section_qualified =
                format!("{}/{}", spec.section.label(), spec.stem).to_ascii_lowercase();
            if spec.stem.to_ascii_lowercase() == q
                || spec.pname.to_ascii_lowercase() == q
                || qualified == q
                || section_qualified == q
            {
                if !matched.iter().any(|m: &NixPackageSpec| m.path == spec.path) {
                    matched.push(spec.clone());
                }
                found = true;
            }
        }
        if !found {
            unmatched.push(query.clone());
        }
    }

    if !unmatched.is_empty() {
        let available: Vec<String> = all_specs
            .iter()
            .map(|s| format!("{}/{}", s.section.dir_name(), s.stem))
            .collect();
        return Err(format!(
            "unknown package/overlay target(s): {} (available: {})",
            unmatched.join(", "),
            available.join(", ")
        ));
    }

    Ok(matched)
}

fn collect_section(
    repo_root: &Path,
    section: Section,
    out: &mut Vec<NixPackageSpec>,
) -> Result<(), String> {
    let dir = repo_root.join(section.dir_name());
    if !dir.is_dir() {
        return Ok(());
    }

    let default_nix = std::fs::read_to_string(dir.join("default.nix")).ok();
    let mut files: Vec<PathBuf> = std::fs::read_dir(&dir)
        .map_err(|err| format!("failed to read {}: {err}", dir.display()))?
        .filter_map(Result::ok)
        .map(|entry| entry.path())
        .filter(|path| {
            path.is_file()
                && path.extension().is_some_and(|ext| ext == "nix")
                && path.file_name().is_some_and(|name| name != "default.nix")
        })
        .collect();
    files.sort();

    for path in files {
        let content = std::fs::read_to_string(&path)
            .map_err(|err| format!("failed to read {}: {err}", path.display()))?;
        let stem = path
            .file_stem()
            .and_then(|s| s.to_str())
            .unwrap_or_default()
            .to_string();
        let active = default_nix
            .as_deref()
            .is_none_or(|src| is_entry_active(src, &stem));
        out.push(parse_nix_package(&path, &content, section, active));
    }

    Ok(())
}

/// Determine whether `./<stem>.nix` is referenced outside line comments in `default.nix`.
fn is_entry_active(default_nix: &str, stem: &str) -> bool {
    let needle = format!("./{stem}.nix");
    for line in default_nix.lines() {
        let code = strip_line_comment(line);
        if code.contains(&needle) {
            return true;
        }
    }
    false
}

fn strip_line_comment(line: &str) -> &str {
    let mut in_string = false;
    let mut escaped = false;
    for (idx, ch) in line.char_indices() {
        if in_string {
            if escaped {
                escaped = false;
            } else if ch == '\\' {
                escaped = true;
            } else if ch == '"' {
                in_string = false;
            }
        } else if ch == '"' {
            in_string = true;
        } else if ch == '#' {
            return &line[..idx];
        }
    }
    line
}

// ---------------------------------------------------------------------------
// Nix source lexer & extractor
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, PartialEq, Eq)]
enum TokenKind {
    Ident(String),
    Str { value: String, span: Span },
    Equals,
    Semi,
    Dot,
    LBrace,
    RBrace,
    Other,
}

#[derive(Debug, Clone)]
struct Token {
    kind: TokenKind,
}

fn tokenize_nix(input: &str) -> Vec<Token> {
    let bytes = input.as_bytes();
    let mut tokens = Vec::new();
    let mut i = 0;

    while i < bytes.len() {
        let b = bytes[i];
        if b.is_ascii_whitespace() {
            i += 1;
            continue;
        }

        // Line comment `# ...`
        if b == b'#' {
            while i < bytes.len() && bytes[i] != b'\n' {
                i += 1;
            }
            continue;
        }

        // Block comment `/* ... */`
        if b == b'/' && bytes.get(i + 1) == Some(&b'*') {
            i += 2;
            while i + 1 < bytes.len() && !(bytes[i] == b'*' && bytes[i + 1] == b'/') {
                i += 1;
            }
            i = (i + 2).min(bytes.len());
            continue;
        }

        // Double-quoted string literal `"..."` (supports `${...}` interpolation)
        if b == b'"' {
            let content_start = i + 1;
            i += 1;
            let mut value = String::new();
            while i < bytes.len() {
                if bytes[i] == b'\\' {
                    if i + 1 < bytes.len() {
                        match bytes[i + 1] {
                            b'n' => value.push('\n'),
                            b'r' => value.push('\r'),
                            b't' => value.push('\t'),
                            other => value.push(other as char),
                        }
                        i += 2;
                    } else {
                        i += 1;
                    }
                    continue;
                }
                if bytes[i] == b'$' && bytes.get(i + 1) == Some(&b'{') {
                    let interp_start = i;
                    i += 2;
                    let mut depth = 1usize;
                    while i < bytes.len() && depth > 0 {
                        match bytes[i] {
                            b'{' => depth += 1,
                            b'}' => depth -= 1,
                            b'"' => {
                                i += 1;
                                while i < bytes.len() && bytes[i] != b'"' {
                                    if bytes[i] == b'\\' {
                                        i += 1;
                                    }
                                    i += 1;
                                }
                            }
                            _ => {}
                        }
                        i += 1;
                    }
                    if let Ok(slice) = std::str::from_utf8(&bytes[interp_start..i]) {
                        value.push_str(slice);
                    }
                    continue;
                }
                if bytes[i] == b'"' {
                    let content_end = i;
                    i += 1;
                    tokens.push(Token {
                        kind: TokenKind::Str {
                            value,
                            span: Span {
                                start: content_start,
                                end: content_end,
                            },
                        },
                    });
                    break;
                }
                let ch_start = i;
                while i < bytes.len() && !matches!(bytes[i], b'\\' | b'$' | b'"') {
                    i += 1;
                }
                if let Ok(chunk) = std::str::from_utf8(&bytes[ch_start..i]) {
                    value.push_str(chunk);
                }
            }
            continue;
        }

        // Indented string literal `''...''`
        if b == b'\'' && bytes.get(i + 1) == Some(&b'\'') {
            i += 2;
            while i < bytes.len() {
                if bytes[i] == b'\'' && bytes.get(i + 1) == Some(&b'\'') {
                    if matches!(bytes.get(i + 2), Some(b'\'' | b'$' | b'\\')) {
                        i += 3;
                        continue;
                    }
                    i += 2;
                    break;
                }
                i += 1;
            }
            tokens.push(Token {
                kind: TokenKind::Other,
            });
            continue;
        }

        match b {
            b'=' => {
                tokens.push(Token {
                    kind: TokenKind::Equals,
                });
                i += 1;
            }
            b';' => {
                tokens.push(Token {
                    kind: TokenKind::Semi,
                });
                i += 1;
            }
            b'.' => {
                tokens.push(Token {
                    kind: TokenKind::Dot,
                });
                i += 1;
            }
            b'{' => {
                tokens.push(Token {
                    kind: TokenKind::LBrace,
                });
                i += 1;
            }
            b'}' => {
                tokens.push(Token {
                    kind: TokenKind::RBrace,
                });
                i += 1;
            }
            _ if is_ident_start(b) => {
                let start = i;
                i += 1;
                while i < bytes.len() && is_ident_continue(bytes[i]) {
                    i += 1;
                }
                let ident = std::str::from_utf8(&bytes[start..i])
                    .unwrap_or_default()
                    .to_string();
                tokens.push(Token {
                    kind: TokenKind::Ident(ident),
                });
            }
            _ => {
                tokens.push(Token {
                    kind: TokenKind::Other,
                });
                i += 1;
            }
        }
    }

    tokens
}

fn is_ident_start(b: u8) -> bool {
    b.is_ascii_alphabetic() || b == b'_'
}

fn is_ident_continue(b: u8) -> bool {
    b.is_ascii_alphanumeric() || matches!(b, b'_' | b'-' | b'\'')
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum BlockKind {
    FetchFromGitHub,
    FetchUrl,
    Fod(FodAttr),
    Other,
}

#[derive(Debug, Default)]
struct BlockState {
    kind: Option<BlockKind>,
    owner: Option<String>,
    repo: Option<String>,
    tag_template: Option<String>,
    url: Option<String>,
    hash: Option<(Span, String)>,
}

impl BlockState {
    fn new(kind: BlockKind) -> Self {
        Self {
            kind: Some(kind),
            ..Self::default()
        }
    }
}

fn classify_lbrace(tokens: &[Token], lbrace_idx: usize) -> BlockKind {
    // Look backwards across dotted identifier chains like `prev.rustPlatform.fetchCargoVendor {`.
    if lbrace_idx == 0 {
        return BlockKind::Other;
    }
    if let TokenKind::Ident(name) = &tokens[lbrace_idx - 1].kind {
        return match name.as_str() {
            "fetchFromGitHub" => BlockKind::FetchFromGitHub,
            "fetchurl" => BlockKind::FetchUrl,
            "fetchCargoVendor" => BlockKind::Fod(FodAttr::CargoDeps),
            "fetchPnpmDeps" | "fetchDeps" => BlockKind::Fod(FodAttr::PnpmDeps),
            "fetchYarnDeps" | "mkYarnCache" => BlockKind::Fod(FodAttr::YarnOfflineCache),
            "fetchNpmDeps" => BlockKind::Fod(FodAttr::NpmDeps),
            _ => BlockKind::Other,
        };
    }
    BlockKind::Other
}

fn parse_nix_package(path: &Path, content: &str, section: Section, active: bool) -> NixPackageSpec {
    let stem = path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or_default()
        .to_string();

    let tokens = tokenize_nix(content);
    let mut stack = vec![BlockState::new(BlockKind::Other)];

    let mut pname: Option<String> = None;
    let mut version: Option<String> = None;
    let mut version_span: Option<Span> = None;
    let mut homepage: Option<String> = None;
    let mut changelog: Option<String> = None;
    let mut github: Option<GitHubSource> = None;
    let mut extra_fods: Vec<FodEntry> = Vec::new();
    let mut url_entries: Vec<UrlHashEntry> = Vec::new();

    let mut i = 0;
    while i < tokens.len() {
        match &tokens[i].kind {
            TokenKind::LBrace => {
                let kind = classify_lbrace(&tokens, i);
                stack.push(BlockState::new(kind));
                i += 1;
            }
            TokenKind::RBrace => {
                if stack.len() > 1 {
                    let popped = stack.pop().expect("stack non-empty");
                    finalize_block(popped, &mut github, &mut extra_fods, &mut url_entries);
                }
                i += 1;
            }
            TokenKind::Ident(key)
                if matches!(tokens.get(i + 1).map(|t| &t.kind), Some(TokenKind::Equals)) =>
            {
                if let Some(TokenKind::Str { value, span }) = tokens.get(i + 2).map(|t| &t.kind) {
                    let val = value.clone();
                    let span = *span;
                    let current_kind = stack.last().and_then(|b| b.kind);

                    match current_kind {
                        Some(BlockKind::FetchFromGitHub) => {
                            let block = stack.last_mut().expect("stack non-empty");
                            match key.as_str() {
                                "owner" => block.owner = Some(val),
                                "repo" => block.repo = Some(val),
                                "tag" | "rev" => block.tag_template = Some(val),
                                "hash" | "sha256" => block.hash = Some((span, val)),
                                _ => {}
                            }
                        }
                        Some(BlockKind::Fod(_)) => {
                            if matches!(key.as_str(), "hash" | "sha256") {
                                stack.last_mut().expect("stack non-empty").hash = Some((span, val));
                            }
                        }
                        Some(BlockKind::FetchUrl | BlockKind::Other) | None => {
                            let block = stack.last_mut().expect("stack non-empty");
                            match key.as_str() {
                                "pname" if pname.is_none() => pname = Some(val),
                                "version" if version.is_none() => {
                                    version = Some(val);
                                    version_span = Some(span);
                                }
                                "homepage" if homepage.is_none() => homepage = Some(val),
                                "changelog" if changelog.is_none() => changelog = Some(val),
                                "url" => block.url = Some(val),
                                "sha256" | "hash" => block.hash = Some((span, val)),
                                "cargoHash" => extra_fods.push(FodEntry {
                                    kind: FodAttr::CargoDeps,
                                    hash_span: span,
                                    current_hash: val,
                                }),
                                "vendorHash" => extra_fods.push(FodEntry {
                                    kind: FodAttr::GoModules,
                                    hash_span: span,
                                    current_hash: val,
                                }),
                                "npmDepsHash" => extra_fods.push(FodEntry {
                                    kind: FodAttr::NpmDeps,
                                    hash_span: span,
                                    current_hash: val,
                                }),
                                _ => {}
                            }
                        }
                    }

                    i += 3;
                    continue;
                }
                i += 1;
            }
            _ => i += 1,
        }
    }

    let resolved_pname = pname.unwrap_or_else(|| stem.clone());

    let source = if let Some(gh) = github {
        SourceKind::FetchFromGitHub {
            github: gh,
            extra_fods,
        }
    } else if !url_entries.is_empty() {
        if let Some((owner, repo, tag_prefix)) =
            detect_github_from_urls(&url_entries, homepage.as_deref(), changelog.as_deref())
        {
            SourceKind::FetchUrl {
                owner,
                repo,
                tag_prefix,
                entries: url_entries,
            }
        } else {
            SourceKind::Local
        }
    } else {
        SourceKind::Local
    };

    NixPackageSpec {
        section,
        stem,
        pname: resolved_pname,
        path: path.to_path_buf(),
        active,
        version,
        version_span,
        source,
    }
}

fn finalize_block(
    block: BlockState,
    github: &mut Option<GitHubSource>,
    extra_fods: &mut Vec<FodEntry>,
    url_entries: &mut Vec<UrlHashEntry>,
) {
    match block.kind {
        Some(BlockKind::FetchFromGitHub) => {
            if github.is_none()
                && let (Some(owner), Some(repo), Some((hash_span, current_hash))) =
                    (block.owner, block.repo, block.hash)
            {
                *github = Some(GitHubSource {
                    owner,
                    repo,
                    tag_template: block.tag_template,
                    hash_span,
                    current_hash,
                });
            }
        }
        Some(BlockKind::Fod(kind)) => {
            if let Some((hash_span, current_hash)) = block.hash {
                extra_fods.push(FodEntry {
                    kind,
                    hash_span,
                    current_hash,
                });
            }
        }
        Some(BlockKind::FetchUrl | BlockKind::Other) | None => {
            if let (Some(url_template), Some((hash_span, current_hash))) = (block.url, block.hash) {
                url_entries.push(UrlHashEntry {
                    url_template,
                    hash_span,
                    current_hash,
                });
            }
        }
    }
}

fn detect_github_from_urls(
    entries: &[UrlHashEntry],
    homepage: Option<&str>,
    changelog: Option<&str>,
) -> Option<(String, String, String)> {
    for entry in entries {
        if let Some(parsed) = parse_github_release_url(&entry.url_template) {
            return Some(parsed);
        }
    }
    for url in [changelog, homepage].into_iter().flatten() {
        if let Some((owner, repo)) = parse_github_repo_url(url) {
            return Some((owner, repo, "v".to_string()));
        }
    }
    None
}

fn parse_github_release_url(url: &str) -> Option<(String, String, String)> {
    let rest = url
        .strip_prefix("https://github.com/")
        .or_else(|| url.strip_prefix("http://github.com/"))?;
    let parts: Vec<&str> = rest.split('/').collect();
    if parts.len() >= 5 && parts[2] == "releases" && parts[3] == "download" {
        let tag_template = parts[4];
        let prefix = tag_template
            .split("${version}")
            .next()
            .unwrap_or("v")
            .to_string();
        return Some((parts[0].to_string(), parts[1].to_string(), prefix));
    }
    None
}

fn parse_github_repo_url(url: &str) -> Option<(String, String)> {
    let rest = url
        .strip_prefix("https://github.com/")
        .or_else(|| url.strip_prefix("http://github.com/"))?;
    let mut parts = rest.split('/').filter(|p| !p.is_empty());
    let owner = parts.next()?.to_string();
    let repo = parts.next()?.trim_end_matches(".git").to_string();
    Some((owner, repo))
}

// ---------------------------------------------------------------------------
// GitHub release resolution & version comparison
// ---------------------------------------------------------------------------

fn fetch_latest_release(
    owner: &str,
    repo: &str,
    current_version: &str,
    pname: &str,
    tag_prefix: &str,
) -> Result<UpstreamRelease, String> {
    let release_endpoint = format!("repos/{owner}/{repo}/releases/latest");
    if let Ok(val) = fetch_github_json(&release_endpoint) {
        return parse_release_json(&val);
    }

    // Fall back to tags for repositories that tag releases without GitHub Releases.
    let tags_endpoint = format!("repos/{owner}/{repo}/tags?per_page=20");
    let val = fetch_github_json(&tags_endpoint)?;
    let tags = val
        .as_array()
        .ok_or_else(|| format!("unexpected tags JSON for {owner}/{repo}"))?;

    let best = tags
        .iter()
        .filter_map(|item| item.get("name").and_then(JsonValue::as_str))
        .filter(|tag| !is_prerelease_tag(tag))
        .max_by(|a, b| {
            let va = normalize_tag(a, current_version, pname, tag_prefix);
            let vb = normalize_tag(b, current_version, pname, tag_prefix);
            compare_versions(&va, &vb)
        })
        .ok_or_else(|| format!("no releases or tags found for {owner}/{repo}"))?;

    Ok(UpstreamRelease {
        tag_name: best.to_string(),
        assets: Vec::new(),
    })
}

fn fetch_github_json(endpoint: &str) -> Result<JsonValue, String> {
    if tool::which("gh").is_some()
        && let Ok(out) = cmd::output("gh", &["api", endpoint])
        && out.status.success()
        && let Ok(parsed) = json::parse(&out.stdout)
    {
        return Ok(parsed);
    }

    let url = format!("https://api.github.com/{endpoint}");
    let out = cmd::output(
        "curl",
        &[
            "-fsSL",
            "-H",
            "Accept: application/vnd.github+json",
            "-H",
            "User-Agent: coffee-updater",
            &url,
        ],
    )
    .map_err(|err| format!("failed to run curl: {err}"))?;

    if !out.status.success() {
        let msg = out.stderr.trim();
        return Err(if msg.is_empty() {
            format!("GitHub API request failed for {endpoint}")
        } else {
            msg.to_string()
        });
    }

    json::parse(&out.stdout).map_err(|err| format!("invalid GitHub JSON for {endpoint}: {err}"))
}

fn parse_release_json(val: &JsonValue) -> Result<UpstreamRelease, String> {
    let tag_name = val
        .get("tag_name")
        .and_then(JsonValue::as_str)
        .ok_or_else(|| "GitHub release JSON missing `tag_name`".to_string())?
        .to_string();

    let mut assets = Vec::new();
    if let Some(items) = val.get("assets").and_then(JsonValue::as_array) {
        for item in items {
            let Some(name) = item.get("name").and_then(JsonValue::as_str) else {
                continue;
            };
            let Some(download_url) = item.get("browser_download_url").and_then(JsonValue::as_str)
            else {
                continue;
            };
            let sha256_hex = item
                .get("digest")
                .and_then(JsonValue::as_str)
                .and_then(|d| d.strip_prefix("sha256:"))
                .map(str::to_string);

            assets.push(ReleaseAsset {
                name: name.to_string(),
                download_url: download_url.to_string(),
                sha256_hex,
            });
        }
    }

    Ok(UpstreamRelease { tag_name, assets })
}

fn is_prerelease_tag(tag: &str) -> bool {
    let lower = tag.to_ascii_lowercase();
    lower.contains("-alpha")
        || lower.contains("-beta")
        || lower.contains("-rc")
        || lower.contains("-dev")
        || lower.contains("-nightly")
}

fn infer_tag_prefix(tag_template: Option<&str>) -> String {
    match tag_template {
        Some(t) => t.split("${version}").next().unwrap_or("v").to_string(),
        None => "v".to_string(),
    }
}

fn normalize_tag(tag: &str, current_version: &str, pname: &str, tag_prefix: &str) -> String {
    if !tag_prefix.is_empty()
        && !current_version.starts_with(tag_prefix)
        && let Some(stripped) = tag.strip_prefix(tag_prefix)
    {
        return stripped.to_string();
    }
    let pname_v = format!("{pname}-v");
    let pname_dash = format!("{pname}-");
    if !current_version.starts_with(&pname_dash) {
        if let Some(stripped) = tag.strip_prefix(&pname_v) {
            return stripped.to_string();
        }
        if let Some(stripped) = tag.strip_prefix(&pname_dash) {
            return stripped.to_string();
        }
    }
    if !current_version.starts_with('v')
        && let Some(stripped) = tag.strip_prefix('v')
    {
        return stripped.to_string();
    }
    tag.to_string()
}

fn parse_version_segments(s: &str) -> Vec<(Option<u64>, &str)> {
    s.split(['.', '-', '+'])
        .map(|part| (part.parse::<u64>().ok(), part))
        .collect()
}

fn compare_versions(a: &str, b: &str) -> Ordering {
    let sa = parse_version_segments(a);
    let sb = parse_version_segments(b);
    let len = sa.len().max(sb.len());

    for i in 0..len {
        match (sa.get(i), sb.get(i)) {
            (Some((Some(na), _)), Some((Some(nb), _))) => match na.cmp(nb) {
                Ordering::Equal => {}
                ord => return ord,
            },
            (Some((_, pa)), Some((_, pb))) => match pa.cmp(pb) {
                Ordering::Equal => {}
                ord => return ord,
            },
            (Some((Some(0), _)), None) | (None, Some((Some(0), _))) => {}
            (Some(_), None) => return Ordering::Greater,
            (None, Some(_)) => return Ordering::Less,
            (None, None) => return Ordering::Equal,
        }
    }
    Ordering::Equal
}

// ---------------------------------------------------------------------------
// Update execution
// ---------------------------------------------------------------------------

#[derive(Debug)]
enum CheckStatus {
    SkippedLocal,
    UpToDate { version: String },
    Outdated(Box<UpdateCandidate>),
    Failed(String),
}

fn check_package(spec: &NixPackageSpec, out: &Printer) -> CheckStatus {
    let (owner, repo, tag_prefix) = match &spec.source {
        SourceKind::Local => return CheckStatus::SkippedLocal,
        SourceKind::FetchUrl {
            owner,
            repo,
            tag_prefix,
            ..
        } => (owner.as_str(), repo.as_str(), tag_prefix.clone()),
        SourceKind::FetchFromGitHub { github, .. } => (
            github.owner.as_str(),
            github.repo.as_str(),
            infer_tag_prefix(github.tag_template.as_deref()),
        ),
    };

    let Some(current_version) = spec.version.as_deref() else {
        return CheckStatus::Failed("missing `version = \"...\"` attribute".to_string());
    };
    let Some(version_span) = spec.version_span else {
        return CheckStatus::Failed("could not locate `version` string literal".to_string());
    };

    out.step(
        "github",
        &[
            format!("{owner}/{repo}"),
            format!("current={current_version}"),
        ],
    );

    let release = match fetch_latest_release(owner, repo, current_version, &spec.pname, &tag_prefix)
    {
        Ok(rel) => rel,
        Err(err) => return CheckStatus::Failed(err),
    };

    let latest_version =
        normalize_tag(&release.tag_name, current_version, &spec.pname, &tag_prefix);

    if compare_versions(current_version, &latest_version) != Ordering::Less {
        return CheckStatus::UpToDate {
            version: current_version.to_string(),
        };
    }

    CheckStatus::Outdated(Box::new(UpdateCandidate {
        spec: spec.clone(),
        current_version: current_version.to_string(),
        latest_version,
        version_span,
        release,
    }))
}

fn prompt_selection(candidates: &[&UpdateCandidate], out: &Printer) -> Result<Vec<usize>, String> {
    out.rule();
    out.line("Available updates:".bold());

    let name_width = candidates
        .iter()
        .map(|c| c.spec.stem.len())
        .max()
        .unwrap_or(0);
    let section_width = candidates
        .iter()
        .map(|c| {
            if c.spec.active {
                c.spec.section.label().len()
            } else {
                c.spec.section.label().len() + " (inactive)".len()
            }
        })
        .max()
        .unwrap_or(0);
    let current_width = candidates
        .iter()
        .map(|c| c.current_version.len())
        .max()
        .unwrap_or(0);

    for (idx, cand) in candidates.iter().enumerate() {
        let num = format!("[{}]", idx + 1).cyan().bold();
        let section_label = if cand.spec.active {
            cand.spec.section.label().to_string()
        } else {
            format!("{} (inactive)", cand.spec.section.label())
        };
        out.line(format!(
            "  {num} {:<name_width$}  {:<section_width$}  {:<current_width$} -> {}",
            cand.spec.stem.bold(),
            section_label.dimmed(),
            cand.current_version.yellow(),
            cand.latest_version.green().bold(),
        ));
    }

    let choices: Vec<(&str, &str)> = candidates
        .iter()
        .map(|c| (c.spec.stem.as_str(), c.spec.pname.as_str()))
        .collect();

    let stdin = std::io::stdin();
    let mut reader = stdin.lock();
    let mut stdout = std::io::stdout();

    loop {
        let prompt = if candidates.len() == 1 {
            "Select package to update (1 / y / all / none) [none]: "
        } else {
            "Select packages to update (e.g. 1,2 / 1-2 / name / all / none) [none]: "
        };
        print!("{prompt}");
        stdout
            .flush()
            .map_err(|err| format!("failed to flush stdout: {err}"))?;

        let mut line = String::new();
        let bytes = reader
            .read_line(&mut line)
            .map_err(|err| format!("failed to read selection: {err}"))?;
        if bytes == 0 {
            return Ok(Vec::new());
        }

        match parse_selection(&line, &choices) {
            Ok(indices) => return Ok(indices),
            Err(err) => out.warn(err),
        }
    }
}

/// Parse an interactive selection string into sorted, deduplicated 0-based indices.
fn parse_selection(input: &str, choices: &[(&str, &str)]) -> Result<Vec<usize>, String> {
    let trimmed = input.trim();
    if trimmed.is_empty() {
        return Ok(Vec::new());
    }

    let lower = trimmed.to_ascii_lowercase();
    match lower.as_str() {
        "none" | "n" | "0" | "q" | "quit" => return Ok(Vec::new()),
        "all" | "a" | "*" => return Ok((0..choices.len()).collect()),
        "y" | "yes" => {
            if choices.len() == 1 {
                return Ok(vec![0]);
            }
            return Err(
                "type `all` to update everything, or specify numbers/names (e.g. 1,2)".to_string(),
            );
        }
        _ => {}
    }

    let mut selected = Vec::new();
    let mut seen = HashSet::new();
    let mut push_idx = |idx: usize| {
        if seen.insert(idx) {
            selected.push(idx);
        }
    };

    for token in trimmed.split(|c: char| c == ',' || c.is_ascii_whitespace()) {
        if token.is_empty() {
            continue;
        }

        if let Some((start_raw, end_raw)) = token.split_once('-')
            && let (Ok(start), Ok(end)) = (start_raw.parse::<usize>(), end_raw.parse::<usize>())
        {
            if start == 0 || end == 0 || start > end || end > choices.len() {
                return Err(format!(
                    "range `{token}` is out of bounds (valid: 1..={})",
                    choices.len()
                ));
            }
            for num in start..=end {
                push_idx(num - 1);
            }
            continue;
        }

        if let Ok(num) = token.parse::<usize>() {
            if num == 0 || num > choices.len() {
                return Err(format!(
                    "selection `{num}` is out of bounds (valid: 1..={})",
                    choices.len()
                ));
            }
            push_idx(num - 1);
            continue;
        }

        let token_lower = token.to_ascii_lowercase();
        let matched: Vec<usize> = choices
            .iter()
            .enumerate()
            .filter_map(|(idx, (stem, pname))| {
                (stem.to_ascii_lowercase() == token_lower
                    || pname.to_ascii_lowercase() == token_lower)
                    .then_some(idx)
            })
            .collect();

        if matched.is_empty() {
            return Err(format!("unknown selection `{token}`"));
        }
        for idx in matched {
            push_idx(idx);
        }
    }

    selected.sort_unstable();
    Ok(selected)
}

fn apply_update(repo_root: &Path, cand: &UpdateCandidate, args: &UpArgs, out: &Printer) -> Outcome {
    let spec = &cand.spec;
    let update_result = match &spec.source {
        SourceKind::Local => return Outcome::SkippedLocal,
        SourceKind::FetchUrl { entries, .. } => update_fetchurl(
            spec,
            cand.version_span,
            &cand.current_version,
            &cand.latest_version,
            entries,
            &cand.release,
            out,
        ),
        SourceKind::FetchFromGitHub { github, extra_fods } => update_fetch_from_github(
            repo_root,
            spec,
            cand.version_span,
            &cand.latest_version,
            github,
            extra_fods,
            out,
        ),
    };

    if let Err(err) = update_result {
        return Outcome::Failed(err);
    }

    if args.build {
        out.step(
            "nix build",
            &[spec.stem.clone(), cand.latest_version.clone()],
        );
        if let Err(err) = build_derivation(repo_root, spec, None) {
            return Outcome::Failed(format!("updated file, but `nix build` failed: {err}"));
        }
    }

    out.ok(format!(
        "{} [{}]: {} -> {}",
        spec.stem,
        spec.section.label(),
        cand.current_version,
        cand.latest_version
    ));

    Outcome::Updated {
        from: cand.current_version.clone(),
        to: cand.latest_version.clone(),
    }
}

fn update_fetchurl(
    spec: &NixPackageSpec,
    version_span: Span,
    current_version: &str,
    latest_version: &str,
    entries: &[UrlHashEntry],
    release: &UpstreamRelease,
    out: &Printer,
) -> Result<(), String> {
    let original = std::fs::read_to_string(&spec.path)
        .map_err(|err| format!("failed to read {}: {err}", spec.path.display()))?;

    let mut edits = Vec::with_capacity(entries.len() + 1);
    edits.push((version_span, latest_version.to_string()));

    for entry in entries {
        let rendered_url = render_url(
            &entry.url_template,
            &spec.pname,
            current_version,
            latest_version,
        );
        let sri_hash = resolve_url_sri_hash(&rendered_url, release, out)?;
        let formatted_hash = format_hash_like(&sri_hash, &entry.current_hash)?;
        edits.push((entry.hash_span, formatted_hash));
    }

    let updated = apply_edits(&original, &edits);
    std::fs::write(&spec.path, updated)
        .map_err(|err| format!("failed to write {}: {err}", spec.path.display()))
}

fn render_url(template: &str, pname: &str, old_version: &str, new_version: &str) -> String {
    if template.contains("${version}") {
        template
            .replace("${version}", new_version)
            .replace("${pname}", pname)
    } else {
        template
            .replace(old_version, new_version)
            .replace("${pname}", pname)
    }
}

fn resolve_url_sri_hash(
    url: &str,
    release: &UpstreamRelease,
    out: &Printer,
) -> Result<String, String> {
    let filename = url.rsplit('/').next().unwrap_or_default();
    if let Some(asset) = release
        .assets
        .iter()
        .find(|a| a.download_url == url || (!filename.is_empty() && a.name == filename))
        && let Some(hex) = &asset.sha256_hex
    {
        return json::hex_sha256_to_sri(hex);
    }

    out.step(
        "nix",
        &["store".into(), "prefetch-file".into(), url.to_string()],
    );
    let res = cmd::output("nix", &["store", "prefetch-file", "--json", url])
        .map_err(|err| format!("failed to run `nix store prefetch-file`: {err}"))?;
    if !res.status.success() {
        return Err(format!(
            "`nix store prefetch-file` failed for {url}: {}",
            tail_error(&res.stderr)
        ));
    }

    let parsed = json::parse(&res.stdout)
        .map_err(|err| format!("failed to parse `nix store prefetch-file` output: {err}"))?;
    parsed
        .get("hash")
        .and_then(JsonValue::as_str)
        .map(str::to_string)
        .ok_or_else(|| "prefetch output missing `hash` field".to_string())
}

fn format_hash_like(sri_hash: &str, existing: &str) -> Result<String, String> {
    if existing.len() == 64 && existing.bytes().all(|b| b.is_ascii_hexdigit()) {
        json::sri_sha256_to_hex(sri_hash)
    } else {
        Ok(sri_hash.to_string())
    }
}

fn update_fetch_from_github(
    repo_root: &Path,
    spec: &NixPackageSpec,
    version_span: Span,
    latest_version: &str,
    github: &GitHubSource,
    extra_fods: &[FodEntry],
    out: &Printer,
) -> Result<(), String> {
    let mut rollback = FileRollback::capture(&spec.path)?;

    // Build ordered list of FOD spans: `src` must come first because `cargoDeps`,
    // `pnpmDeps`, etc. read files from `src`.
    let mut fod_steps: Vec<(FodAttr, Span)> = vec![(FodAttr::Src, github.hash_span)];
    let mut seen = HashSet::from([FodAttr::Src]);
    for entry in extra_fods {
        if seen.insert(entry.kind) {
            fod_steps.push((entry.kind, entry.hash_span));
        }
    }

    // Write `version` and fake hashes so Nix computes every real FOD hash.
    let mut current_text = rollback.original.clone();
    let mut initial_edits: Vec<(Span, String)> = vec![(version_span, latest_version.to_string())];
    for &(_, span) in &fod_steps {
        initial_edits.push((span, FAKE_SRI_HASH.to_string()));
    }
    current_text = apply_edits(&current_text, &initial_edits);
    std::fs::write(&spec.path, &current_text)
        .map_err(|err| format!("failed to write {}: {err}", spec.path.display()))?;

    // Because replacing `FAKE_SRI_HASH` (44+7 chars) with a real SRI hash (51 chars)
    // keeps byte length identical (or shifts later spans if original had a different length),
    // re-parse `spec.path` after each step or track spans dynamically. Re-parsing is trivial
    // and immune to length shifts!
    for (attr, _) in fod_steps {
        out.step("nix build", &[format!("{}.{}", spec.stem, attr.nix_attr())]);

        let real_hash = match resolve_fod_hash(repo_root, spec, attr) {
            Ok(Some(hash)) => hash,
            Ok(None) => continue, // Already valid (or attr absent on derivation)
            Err(err) => return Err(err),
        };

        let reparsed = parse_nix_package(&spec.path, &current_text, spec.section, spec.active);
        let Some(target_span) = find_fod_span(&reparsed, attr) else {
            return Err(format!(
                "lost `{}` hash location while updating {}",
                attr.nix_attr(),
                spec.path.display()
            ));
        };

        current_text = apply_edits(&current_text, &[(target_span, real_hash)]);
        std::fs::write(&spec.path, &current_text)
            .map_err(|err| format!("failed to write {}: {err}", spec.path.display()))?;

        // Confirm the updated FOD hash actually evaluates and builds cleanly.
        build_derivation(repo_root, spec, Some(attr))?;
    }

    rollback.commit();
    Ok(())
}

fn find_fod_span(spec: &NixPackageSpec, attr: FodAttr) -> Option<Span> {
    let SourceKind::FetchFromGitHub { github, extra_fods } = &spec.source else {
        return None;
    };
    if attr == FodAttr::Src {
        return Some(github.hash_span);
    }
    extra_fods
        .iter()
        .find(|entry| entry.kind == attr)
        .map(|entry| entry.hash_span)
}

fn nix_drv_expr(repo_root: &Path, spec: &NixPackageSpec) -> String {
    let root = repo_root.display();
    let file = spec.path.display();
    match spec.section {
        Section::Packages => format!(
            "let f = builtins.getFlake (toString {root}); pkgs = f.lib.mkPkgs builtins.currentSystem; in pkgs.callPackage {file} {{ }}"
        ),
        Section::Overlays => format!(
            "let f = builtins.getFlake (toString {root}); pkgs = f.lib.mkPkgs builtins.currentSystem; o = import {file} pkgs pkgs; in o.{} or (builtins.head (builtins.attrValues o))",
            spec.pname
        ),
    }
}

fn resolve_fod_hash(
    repo_root: &Path,
    spec: &NixPackageSpec,
    attr: FodAttr,
) -> Result<Option<String>, String> {
    let base_expr = nix_drv_expr(repo_root, spec);
    let expr = format!(
        "let d = ({base_expr}); in if d ? {a} then d.{a} else throw \"__COFFEE_MISSING_ATTR__\"",
        a = attr.nix_attr()
    );

    let out = cmd::output("nix", &["build", "--no-link", "--impure", "--expr", &expr])
        .map_err(|err| format!("failed to run `nix build`: {err}"))?;

    if out.status.success() {
        return Ok(None);
    }

    if out.stderr.contains("__COFFEE_MISSING_ATTR__") {
        return Ok(None);
    }

    if let Some(hash) = extract_nix_got_hash(&out.stderr) {
        return Ok(Some(hash));
    }

    Err(format!(
        "`nix build` failed while resolving `{}`: {}",
        attr.nix_attr(),
        tail_error(&out.stderr)
    ))
}

fn build_derivation(
    repo_root: &Path,
    spec: &NixPackageSpec,
    attr: Option<FodAttr>,
) -> Result<(), String> {
    let base_expr = nix_drv_expr(repo_root, spec);
    let expr = match attr {
        Some(a) => format!("({base_expr}).{}", a.nix_attr()),
        None => base_expr,
    };

    let out = cmd::output("nix", &["build", "--no-link", "--impure", "--expr", &expr])
        .map_err(|err| format!("failed to run `nix build`: {err}"))?;

    if out.status.success() {
        Ok(())
    } else {
        Err(tail_error(&out.stderr))
    }
}

/// Extract the `got: sha256-...` hash from Nix fixed-output mismatch output.
fn extract_nix_got_hash(stderr: &str) -> Option<String> {
    let clean = strip_ansi(stderr);
    for line in clean.lines() {
        let trimmed = line.trim();
        if let Some(rest) = trimmed.strip_prefix("got:") {
            let candidate = rest.trim();
            if candidate.starts_with("sha256-")
                || candidate.starts_with("sha512-")
                || candidate.starts_with("sha1-")
            {
                return Some(candidate.to_string());
            }
        }
    }
    None
}

fn strip_ansi(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut chars = input.chars();
    while let Some(ch) = chars.next() {
        if ch == '\u{1b}' {
            for c in chars.by_ref() {
                if c.is_ascii_alphabetic() {
                    break;
                }
            }
            continue;
        }
        out.push(ch);
    }
    out
}

fn tail_error(stderr: &str) -> String {
    let clean = strip_ansi(stderr);
    let lines: Vec<&str> = clean
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty())
        .collect();
    let start = lines.len().saturating_sub(6);
    let summary = lines[start..].join(" | ");

    // When a dependency derivation fails (e.g. cargo-deps-vendor-staging),
    // Nix prints `nix log /nix/store/...drv`; read its tail so the root cause
    // is surfaced directly.
    if let Some(drv) = lines
        .iter()
        .find_map(|line| line.strip_prefix("nix log "))
        .map(str::trim)
        .filter(|p| {
            p.starts_with("/nix/store/")
                && Path::new(p)
                    .extension()
                    .is_some_and(|ext| ext.eq_ignore_ascii_case("drv"))
        })
        && let Ok(log_out) = cmd::output("nix", &["log", drv])
        && log_out.status.success()
    {
        let log_lines: Vec<&str> = log_out
            .stdout
            .lines()
            .map(str::trim)
            .filter(|l| !l.is_empty() && !l.starts_with("@nix "))
            .collect();
        if !log_lines.is_empty() {
            let log_start = log_lines.len().saturating_sub(4);
            return format!("{summary} [log: {}]", log_lines[log_start..].join(" | "));
        }
    }

    summary
}

fn apply_edits(source: &str, edits: &[(Span, String)]) -> String {
    let mut sorted = edits.to_vec();
    sorted.sort_by_key(|item| std::cmp::Reverse(item.0.start));

    let mut out = source.to_string();
    for (span, replacement) in sorted {
        out.replace_range(span.start..span.end, &replacement);
    }
    out
}

fn print_summary(results: &[PackageResult], out: &Printer) {
    if out.is_quiet() {
        return;
    }

    out.rule();
    let rows: Vec<Vec<String>> = results
        .iter()
        .map(|r| {
            let section_col = if r.active {
                r.section.label().to_string()
            } else {
                format!("{} (inactive)", r.section.label())
            };
            let status_col = match &r.outcome {
                Outcome::UpToDate { version } => {
                    format!("up to date ({version})").dimmed().to_string()
                }
                Outcome::Updated { from, to } => {
                    format!("{from} -> {to}").green().bold().to_string()
                }
                Outcome::WouldUpdate { from, to } => {
                    format!("{from} -> {to} (dry run)").magenta().to_string()
                }
                Outcome::SkippedByUser { from, to } => {
                    format!("{from} -> {to} (skipped)").dimmed().to_string()
                }
                Outcome::SkippedLocal => "local (skipped)".dimmed().to_string(),
                Outcome::Failed(msg) => format!("failed: {msg}").red().to_string(),
            };
            vec![r.name.clone(), section_col, status_col]
        })
        .collect();

    ui::table(
        &["Package", "Section", "Status"],
        &rows,
        &[Align::Left, Align::Left, Align::Left],
    );
}

#[cfg(test)]
mod tests {
    use super::{
        FodAttr, Section, SourceKind, apply_edits, compare_versions, extract_nix_got_hash,
        is_entry_active, normalize_tag, parse_nix_package, render_url,
    };
    use std::path::Path;

    #[test]
    fn parses_zuse_style_multi_arch_fetchurl() {
        let nix = r#"
{ lib, stdenv, fetchurl }:
let
  pname = "zuse";
  version = "0.26.1";
  sources = {
    "aarch64-darwin" = {
      url = "https://github.com/opcodehq/zuse/releases/download/v${version}/zuse-${version}-macos-aarch64.tar.gz";
      sha256 = "sha256-aFw5KuMUshVp3sEk5nOI38AL7pkA5+xftP0p540KVQg=";
    };
    "x86_64-darwin" = {
      url = "https://github.com/opcodehq/zuse/releases/download/v${version}/zuse-${version}-macos-x86_64.tar.gz";
      sha256 = "sha256-DX7gH8B03dBWMBkWrPc1y2PDG4eGh50Ug3NNxJZPyUA=";
    };
  };
in stdenv.mkDerivation { inherit pname version; }
"#;
        let spec = parse_nix_package(Path::new("pkgs/zuse.nix"), nix, Section::Packages, true);
        assert_eq!(spec.pname, "zuse");
        assert_eq!(spec.version.as_deref(), Some("0.26.1"));
        let SourceKind::FetchUrl {
            owner,
            repo,
            tag_prefix,
            entries,
        } = &spec.source
        else {
            panic!("expected FetchUrl");
        };
        assert_eq!(owner, "opcodehq");
        assert_eq!(repo, "zuse");
        assert_eq!(tag_prefix, "v");
        assert_eq!(entries.len(), 2);

        let updated = apply_edits(
            nix,
            &[
                (spec.version_span.unwrap(), "0.27.10".to_string()),
                (entries[0].hash_span, "sha256-NEW1=".to_string()),
                (entries[1].hash_span, "sha256-NEW2=".to_string()),
            ],
        );
        assert!(updated.contains("version = \"0.27.10\";"));
        assert!(updated.contains("sha256 = \"sha256-NEW1=\";"));
        assert!(updated.contains("sha256 = \"sha256-NEW2=\";"));
    }

    #[test]
    fn parses_rayburst_overlay_with_github_cargo_and_pnpm_fods() {
        let nix = r#"
final: prev:
let
  rayburst = (prev.rayburst or prev.motrix-next).overrideAttrs (oldAttrs: rec {
    pname = "rayburst";
    version = "4.0.1";

    src = prev.fetchFromGitHub {
      owner = "AnInsomniacy";
      repo = "rayburst";
      tag = "v${version}";
      hash = "sha256-ViMwZA3HsouYH7bV5BWPuNrOxT1ySfOruBRIyPrasgw=";
    };

    cargoDeps = prev.rustPlatform.fetchCargoVendor {
      inherit src;
      sourceRoot = "${pname}-${version}/${oldAttrs.cargoRoot}";
      hash = "sha256-5OkOO9jnI9/CSGN7S5MGfAPWBGYz1PPYzHWm0=";
    };

    pnpmDeps = prev.fetchPnpmDeps {
      inherit pname version src;
      pnpm = prev.pnpm_11;
      hash = "sha256-zFV87FMMtJQXcus3p0OQDUQ1yVgJ0RgN2EangBw6Y1s=";
      fetcherVersion = 4;
    };
  });
in { inherit rayburst; }
"#;
        let spec = parse_nix_package(
            Path::new("overlays/rayburst.nix"),
            nix,
            Section::Overlays,
            false,
        );
        assert_eq!(spec.pname, "rayburst");
        assert_eq!(spec.version.as_deref(), Some("4.0.1"));
        assert!(!spec.active);

        let SourceKind::FetchFromGitHub { github, extra_fods } = &spec.source else {
            panic!("expected FetchFromGitHub");
        };
        assert_eq!(github.owner, "AnInsomniacy");
        assert_eq!(github.repo, "rayburst");
        assert_eq!(github.tag_template.as_deref(), Some("v${version}"));
        assert_eq!(extra_fods.len(), 2);
        assert_eq!(extra_fods[0].kind, FodAttr::CargoDeps);
        assert_eq!(extra_fods[1].kind, FodAttr::PnpmDeps);
    }

    #[test]
    fn detects_local_packages_without_upstream_fetchers() {
        let nix = r#"
{ pkgs, rustPlatform }:
rustPlatform.buildRustPackage {
  pname = "coffee";
  version = "0.2.0";
  src = ../.;
}
"#;
        let spec = parse_nix_package(Path::new("pkgs/coffee.nix"), nix, Section::Packages, true);
        assert!(matches!(spec.source, SourceKind::Local));
    }

    #[test]
    fn detects_active_vs_commented_entries_in_default_nix() {
        let default_nix = r"
{ pkgs, ... }:
{
  zuse = pkgs.callPackage ./zuse.nix { };
  # tinycast = pkgs.callPackage ./tinycast.nix { };
}
";
        assert!(is_entry_active(default_nix, "zuse"));
        assert!(!is_entry_active(default_nix, "tinycast"));
    }

    #[test]
    fn compares_versions_numerically() {
        use std::cmp::Ordering;
        assert_eq!(compare_versions("0.26.1", "0.27.10"), Ordering::Less);
        assert_eq!(compare_versions("0.27.10", "0.27.10"), Ordering::Equal);
        assert_eq!(compare_versions("4.1.3", "4.0.1"), Ordering::Greater);
        assert_eq!(compare_versions("0.10.20", "0.17.0"), Ordering::Less);
    }

    #[test]
    fn extracts_got_hash_from_nix_mismatch_stderr() {
        let stderr = "\u{1b}[31;1merror:\u{1b}[0m hash mismatch in fixed-output derivation '/nix/store/abc-source.drv':\n  specified: sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=\n     got:    sha256-ViMwZA3HsouYH7bV5BWPuNrOxT1ySfOruBRIyPrasgw=\n";
        assert_eq!(
            extract_nix_got_hash(stderr).as_deref(),
            Some("sha256-ViMwZA3HsouYH7bV5BWPuNrOxT1ySfOruBRIyPrasgw=")
        );
    }

    #[test]
    fn normalizes_tags_and_renders_urls() {
        assert_eq!(normalize_tag("v0.27.10", "0.26.1", "zuse", "v"), "0.27.10");
        assert_eq!(
            normalize_tag("rayburst-v4.1.3", "4.0.1", "rayburst", ""),
            "4.1.3"
        );
        assert_eq!(
            render_url(
                "https://github.com/abue-ammar/tinycast/releases/download/v${version}/Tinycast-${version}.dmg",
                "tinycast",
                "0.10.20",
                "0.17.0",
            ),
            "https://github.com/abue-ammar/tinycast/releases/download/v0.17.0/Tinycast-0.17.0.dmg"
        );
    }

    #[test]
    fn parses_interactive_selections() {
        use super::parse_selection;

        let choices = [
            ("tinycast", "tinycast"),
            ("rayburst", "rayburst"),
            ("zuse", "zuse"),
        ];

        assert_eq!(parse_selection("", &choices).unwrap(), Vec::<usize>::new());
        assert_eq!(
            parse_selection("none", &choices).unwrap(),
            Vec::<usize>::new()
        );
        assert_eq!(parse_selection("all", &choices).unwrap(), vec![0, 1, 2]);
        assert_eq!(parse_selection("1, 3", &choices).unwrap(), vec![0, 2]);
        assert_eq!(parse_selection("1-2", &choices).unwrap(), vec![0, 1]);
        assert_eq!(parse_selection("rayburst 1", &choices).unwrap(), vec![0, 1]);
        assert_eq!(parse_selection("3,3,1", &choices).unwrap(), vec![0, 2]);

        assert!(parse_selection("y", &choices).is_err());
        assert!(parse_selection("4", &choices).is_err());
        assert!(parse_selection("0", &choices).is_ok());
        assert!(parse_selection("2-1", &choices).is_err());
        assert!(parse_selection("unknown", &choices).is_err());

        let single = [("zuse", "zuse")];
        assert_eq!(parse_selection("y", &single).unwrap(), vec![0]);
    }
}

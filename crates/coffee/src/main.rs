//! `coffee` — a developer cleanup and maintenance utility.
//!
//! This module only wires the command line to the subcommand implementations.
//! All real work lives in the sibling modules:
//!
//! - [`cli`]     — argument definitions and validation
//! - [`reap`]    — stale, orphaned developer processes
//! - [`cleanup`] — Nix garbage collection policy
//! - [`tmp`]     — stale `/tmp` scratch files
//! - [`deep`]    — optional developer caches and macOS housekeeping
//! - [`doctor`]  — read-only health report
//! - [`notify`]  — macOS notifications
//! - [`tool`]    — locating external tools
//! - [`cmd`]     — spawning external child processes
//! - [`log`]     — whether a child may write to the terminal
//! - [`space`]   — disk size accounting (volumes, directory sizes)
//! - [`ui`]      — shared terminal formatting
//! - [`up`]      — update self-maintained Nix packages and overlays

mod cleanup;
mod cli;
mod clutter;
mod cmd;
mod deep;
mod doctor;
mod json;
mod log;
mod notify;
mod reap;
mod space;
mod space_cmd;
mod tmp;
mod tool;
mod ui;
mod up;

use clap::{CommandFactory, Parser};
use clap_complete::generate;
use cli::{Cli, Commands};
use std::process::ExitCode;

fn main() -> ExitCode {
    let cli = Cli::parse();

    let succeeded = match &cli.command {
        Commands::ReapZombies(args) => reap::run(args),
        Commands::SystemCleanup(args) => cleanup::run(args),
        Commands::CleanTmp(args) => {
            tmp::clean(args.dry_run, args.quiet, args.min_age);
            true
        }
        Commands::CleanClutter(args) => {
            clutter::clean_with_roots(args.dry_run, args.quiet, &args.paths);
            true
        }
        Commands::Doctor(args) => doctor::run(args),
        Commands::Space(args) => space_cmd::run(args),
        Commands::Up(args) => up::run(args),
        Commands::GenerateCompletion(args) => {
            let mut command = Cli::command();
            generate(
                args.shell,
                &mut command,
                args.bin_name.clone(),
                &mut std::io::stdout(),
            );
            true
        }
    };

    if succeeded {
        ExitCode::SUCCESS
    } else {
        ExitCode::FAILURE
    }
}

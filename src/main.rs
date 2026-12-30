use std::process::ExitCode;

use clap::{Parser, Subcommand};

mod adapter;
mod artifacts;
mod commands;
mod config;
mod config_tree;
mod distribution;
mod markdown;
mod models;
mod opencode_config;
mod paths;
mod references;
mod release;
mod relevance;
mod tags;
mod text;
mod tsv;
mod vectors;
mod walk;

/// Cumaru CLI.
#[derive(Parser)]
#[command(version, disable_help_subcommand = true)]
struct Cli {
    #[command(subcommand)]
    command: Option<Command>,
}

/// Supported subcommands.
#[derive(Subcommand)]
enum Command {
    /// List, download and enable, or release optional cached models.
    Model(commands::model::ModelArgs),

    /// Rank local Markdown by query relevance using a cached encoder or lightweight fallback.
    Context(commands::context::ContextArgs),
    /// Show CLI help, command help, or the domains available at main HEAD.
    Help(commands::help::HelpArgs),

    /// Validate the installed configuration, Markdown tree, references, and agent instructions.
    Doctor(commands::doctor::DoctorArgs),
    /// Print CLI identity and check the adopter config version and drift against main HEAD.
    Version,

    /// Install a domain from the main HEAD into the current project.
    Install(commands::install::InstallArgs),

    /// Remove the project installation and every Cumaru-owned adapter artifact.
    Uninstall(commands::uninstall::UninstallArgs),

    /// Preview or apply a same-version project refresh from the main HEAD.
    Update(commands::update::UpdateArgs),

    /// Print the post-install bootstrap steps for this project's domain.
    Bootstrap(commands::bootstrap::BootstrapArgs),

    /// Print the current read-only migration instructions for this project.
    Migrate(commands::migrate::MigrateArgs),

    /// List filesystem candidates and their summaries.
    Tree(commands::tree::TreeArgs),

    /// List H1-H6 Markdown headings with their markers and section start/end lines.
    Map(commands::map::MapArgs),

    /// Print selected line ranges of Markdown files under .cumaru/, each under a resolved header.
    Get(commands::get::GetArgs),

    /// Read, write, and audit balanced semantic tags in Markdown files.
    Tag(commands::tag::TagArgs),

    /// Report which Git-tracked source files the durable specification references.
    Coverage(commands::coverage::CoverageArgs),

    /// Move, copy, create, or remove one path inside .cumaru/ with guardrails.
    Fs(commands::fs::FsArgs),

    /// Install the latest global Cumaru binary, or check release freshness with --check.
    Upgrade(commands::upgrade::UpgradeArgs),

    /// Print deterministic offline context payloads for native agent hooks.
    Hooks(commands::hooks::HooksArgs),

    /// Send one bounded feedback message about Cumaru to the maintainer inbox.
    Feedback(commands::feedback::FeedbackArgs),
}

/// Entry point for the Rust Cumaru CLI; parses argv, runs the selected subcommand, and returns its exit code.
fn main() -> ExitCode {
    let cli = Cli::parse();

    // An invalid tree selector stops every command before it reads or writes.
    if let Err(error) = config::root_override() {
        eprintln!("cumaru: {error}");
        return ExitCode::from(2);
    }

    match cli.command {
        Some(Command::Model(args)) => commands::model::run(args),
        Some(Command::Context(args)) => commands::context::run(args),
        Some(Command::Help(args)) => commands::help::run(args),
        Some(Command::Doctor(args)) => commands::doctor::run(args),
        Some(Command::Version) => commands::version::run(),
        Some(Command::Tree(args)) => commands::tree::run(args),
        Some(Command::Install(args)) => commands::install::run(args),
        Some(Command::Uninstall(args)) => commands::uninstall::run(args),
        Some(Command::Update(args)) => commands::update::run(args),
        Some(Command::Bootstrap(args)) => commands::bootstrap::run(args),
        Some(Command::Migrate(args)) => commands::migrate::run(args),
        Some(Command::Map(args)) => commands::map::run(args),
        Some(Command::Get(args)) => commands::get::run(args),
        Some(Command::Tag(args)) => commands::tag::run(args),
        Some(Command::Coverage(args)) => commands::coverage::run(args),
        Some(Command::Fs(args)) => commands::fs::run(args),
        Some(Command::Upgrade(args)) => commands::upgrade::run(args),
        Some(Command::Hooks(args)) => commands::hooks::run(args),
        Some(Command::Feedback(args)) => commands::feedback::run(args),
        None => commands::doctor::run(commands::doctor::DoctorArgs::default()),
    }
}

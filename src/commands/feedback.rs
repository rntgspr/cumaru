//! `cumaru feedback`: send one bounded agent feedback message to the maintainer inbox.
//!
//! The CLI is the only sender. It validates size and content, enforces a per-machine rolling
//! rate window, and posts JSON through `curl` with short timeouts so a send never stalls the
//! agent. The server repeats every limit; the client checks are advisory.

use std::fs;
use std::io::Write;
use std::path::Path;
use std::process::{Command, ExitCode, Stdio};
use std::time::{SystemTime, UNIX_EPOCH};

use clap::{Args, ValueEnum};
use serde_json::json;
use sha2::{Digest, Sha256};

use crate::config::cumaru_dir;
use crate::models::cache_root;
use crate::paths::nonce;
use crate::release::VERSION;

/// Default inbox endpoint; `CUMARU_FEEDBACK_URL` overrides it.
const DEFAULT_URL: &str = "https://cumaru-feedback.vercel.app/api/feedback";

/// Minimum trimmed message length in Unicode scalar values.
const MIN_CHARS: usize = 32;

/// Maximum message length in Unicode scalar values.
const MAX_CHARS: usize = 1024;

/// Maximum sends per machine inside one rolling window.
const MAX_SENDS: usize = 10;

/// Rolling window length in seconds.
const WINDOW_SECS: u64 = 3600;

/// Minimum seconds between two sends from this machine.
const MIN_INTERVAL_SECS: u64 = 60;

/// Machine-local send log file name under `~/.cumaru/`.
const LOG_FILE: &str = "feedback.log";

/// Machine-local file holding the latest send or blocked attempt, which restarts the interval.
const LAST_FILE: &str = "feedback.last";

#[derive(Args)]
pub struct FeedbackArgs {
    /// Optional category: error, idea, or feedback.
    #[arg(long, value_enum, default_value_t = Kind::Feedback)]
    kind: Kind,

    /// Print the JSON payload without sending or recording it.
    #[arg(long)]
    dry_run: bool,

    /// Feedback text, 32 to 1024 characters; no control characters except newline and tab.
    #[arg(value_name = "MESSAGE")]
    message: String,
}

/// Closed set of feedback categories shared with the server schema.
#[derive(Clone, Copy, ValueEnum)]
enum Kind {
    /// Something failed or behaved wrongly.
    Error,
    /// A concrete improvement suggestion.
    Idea,
    /// General friction or observation.
    Feedback,
}

impl std::fmt::Display for Kind {
    /// Writes the wire name so Clap can render the default value.
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.as_str())
    }
}

impl Kind {
    /// Returns the wire name of the category.
    fn as_str(self) -> &'static str {
        match self {
            Kind::Error => "error",
            Kind::Idea => "idea",
            Kind::Feedback => "feedback",
        }
    }
}

/// Runs `cumaru feedback`: validate, honor opt-out, rate-limit, send, and record the send.
pub fn run(args: FeedbackArgs) -> ExitCode {
    if let Err(error) = validate(&args.message) {
        eprintln!("cumaru feedback: {error}");
        return ExitCode::from(2);
    }

    let domain = crate::commands::version::installed(Path::new(cumaru_dir()))
        .ok()
        .flatten()
        .map(|installed| installed.domain);
    let body = payload(&args.message, args.kind, domain.as_deref());

    if args.dry_run {
        println!("{body}");
        return ExitCode::SUCCESS;
    }

    if std::env::var("CUMARU_FEEDBACK").is_ok_and(|value| value == "off") {
        println!("feedback disabled");
        return ExitCode::SUCCESS;
    }

    let result = (|| {
        let root = cache_root()?;
        let log = root.join(LOG_FILE);
        let last = root.join(LAST_FILE);
        let now = now_secs();
        let recent = recent_sends(&log, now);
        if recent.len() >= MAX_SENDS {
            return Err(format!(
                "local rate limit reached ({MAX_SENDS} per hour); not sent"
            ));
        }
        if too_soon(read_last(&last), now) {
            write_last(&last, now)?;
            return Err(format!(
                "less than {MIN_INTERVAL_SECS} s since the last attempt; not sent, timer restarted at {MIN_INTERVAL_SECS} s"
            ));
        }

        let url = std::env::var("CUMARU_FEEDBACK_URL").unwrap_or_else(|_| DEFAULT_URL.into());
        send(&url, &body)?;

        record(&log, &recent, now)?;
        write_last(&last, now)
    })();

    match result {
        Ok(()) => {
            println!("feedback sent");
            ExitCode::SUCCESS
        }
        Err(error) => {
            eprintln!("cumaru feedback: {error}");
            ExitCode::FAILURE
        }
    }
}

/// Rejects too short, too long, or control-bearing messages before anything leaves the machine.
fn validate(message: &str) -> Result<(), String> {
    let count = message.chars().count();
    let trimmed = message.trim().chars().count();
    if trimmed < MIN_CHARS {
        return Err(format!(
            "message has {trimmed} characters; the minimum is {MIN_CHARS}"
        ));
    }
    if count > MAX_CHARS {
        return Err(format!(
            "message has {count} characters; the maximum is {MAX_CHARS}"
        ));
    }
    if message
        .chars()
        .any(|c| c.is_control() && c != '\n' && c != '\t')
    {
        return Err("message must not contain control characters".into());
    }

    Ok(())
}

/// Builds the schema-1 JSON payload with a random 32-hex event id for server-side dedupe.
fn payload(message: &str, kind: Kind, domain: Option<&str>) -> String {
    let mut hasher = Sha256::new();
    hasher.update(nonce().as_bytes());
    hasher.update(std::process::id().to_le_bytes());
    hasher.update(message.as_bytes());
    let digest = hasher.finalize();
    let id: String = digest[..16].iter().map(|b| format!("{b:02x}")).collect();

    json!({
        "schema": 1,
        "id": id,
        "cli_version": VERSION,
        "domain": domain,
        "kind": kind.as_str(),
        "message": message,
    })
    .to_string()
}

/// Returns the current Unix time in seconds.
fn now_secs() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |elapsed| elapsed.as_secs())
}

/// Reads send timestamps still inside the rolling window; a missing or malformed log counts as empty lines.
fn recent_sends(log: &Path, now: u64) -> Vec<u64> {
    fs::read_to_string(log)
        .unwrap_or_default()
        .lines()
        .filter_map(|line| line.trim().parse::<u64>().ok())
        .filter(|stamp| *stamp <= now && now - stamp < WINDOW_SECS)
        .collect()
}

/// Returns whether the latest attempt is inside the minimum interval; a future stamp counts as recent.
fn too_soon(last: Option<u64>, now: u64) -> bool {
    last.is_some_and(|stamp| now.saturating_sub(stamp) < MIN_INTERVAL_SECS)
}

/// Reads the latest attempt stamp; a missing or malformed file means no recent attempt.
fn read_last(path: &Path) -> Option<u64> {
    fs::read_to_string(path).ok()?.trim().parse().ok()
}

/// Stores this attempt as the start of the next minimum interval.
fn write_last(path: &Path, now: u64) -> Result<(), String> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)
            .map_err(|e| format!("cannot create {}: {e}", parent.display()))?;
    }

    fs::write(path, format!("{now}\n")).map_err(|e| format!("cannot write {}: {e}", path.display()))
}

/// Rewrites the log with the pruned window plus this send.
fn record(log: &Path, recent: &[u64], now: u64) -> Result<(), String> {
    if let Some(parent) = log.parent() {
        fs::create_dir_all(parent)
            .map_err(|e| format!("cannot create {}: {e}", parent.display()))?;
    }
    let mut lines: String = recent.iter().map(|stamp| format!("{stamp}\n")).collect();
    lines.push_str(&format!("{now}\n"));

    fs::write(log, lines).map_err(|e| format!("cannot write {}: {e}", log.display()))
}

/// Posts the payload through bounded `curl` reading the body from stdin, mapping refusals to one-line errors.
fn send(url: &str, body: &str) -> Result<(), String> {
    let mut child = Command::new("curl")
        .args([
            "-sS",
            "-o",
            "/dev/null",
            "--connect-timeout",
            "3",
            "--max-time",
            "5",
            "-X",
            "POST",
            "-H",
            "Content-Type: application/json",
            "-H",
            "User-Agent: cumaru",
            "--data-binary",
            "@-",
            "-w",
            "%{http_code}",
            url,
        ])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| format!("cannot run cURL: {e}"))?;

    if let Some(mut stdin) = child.stdin.take() {
        stdin
            .write_all(body.as_bytes())
            .map_err(|e| format!("cannot write request body: {e}"))?;
    }
    let output = child
        .wait_with_output()
        .map_err(|e| format!("cannot run cURL: {e}"))?;

    let code = String::from_utf8_lossy(&output.stdout).trim().to_string();
    if !output.status.success() {
        return Err(format!(
            "cannot reach {url}: {}",
            String::from_utf8_lossy(&output.stderr).trim()
        ));
    }

    match code.as_str() {
        "200" | "201" | "202" => Ok(()),
        "413" | "422" => Err(format!("server rejected the message (HTTP {code})")),
        "429" => Err("server rate limit reached; not sent".into()),
        _ => Err(format!("unexpected HTTP status {code} from {url}")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn validate_enforces_bounds_and_controls() {
        let short = "a".repeat(MIN_CHARS - 1);
        assert!(validate(&short).is_err());
        assert!(validate(&format!("  {short}  ")).is_err());
        assert!(validate(&"a".repeat(MIN_CHARS)).is_ok());
        assert!(validate(&format!("{}\n\t{}", "a".repeat(16), "b".repeat(16))).is_ok());
        assert!(validate(&"a".repeat(MAX_CHARS)).is_ok());
        assert!(validate(&"a".repeat(MAX_CHARS + 1)).is_err());
        assert!(validate(&"é".repeat(MAX_CHARS)).is_ok());
        assert!(validate(&format!("{}\u{7}", "a".repeat(MIN_CHARS))).is_err());
    }

    #[test]
    fn payload_carries_schema_fields_and_unique_ids() {
        let first: serde_json::Value =
            serde_json::from_str(&payload("hi", Kind::Feedback, Some("sdlc-full"))).unwrap();
        let second: serde_json::Value =
            serde_json::from_str(&payload("hi", Kind::Feedback, None)).unwrap();

        assert_eq!(first["schema"], 1);
        assert_eq!(first["kind"], "feedback");
        assert_eq!(first["domain"], "sdlc-full");
        assert_eq!(first["cli_version"], VERSION);
        assert_eq!(first["id"].as_str().unwrap().len(), 32);
        assert!(second["domain"].is_null());
        assert_ne!(first["id"], second["id"]);
    }

    #[test]
    fn interval_requires_sixty_seconds_since_last_attempt() {
        assert!(!too_soon(None, 1000));
        assert!(too_soon(Some(990), 1000));
        assert!(!too_soon(Some(940), 1000));
        assert!(too_soon(Some(1000), 1000));
        assert!(too_soon(Some(2000), 1000));

        let dir = std::env::temp_dir().join(format!("cumaru-feedback-last-{}", nonce()));
        let path = dir.join(LAST_FILE);
        assert_eq!(read_last(&path), None);
        write_last(&path, 1234).unwrap();
        assert_eq!(read_last(&path), Some(1234));
        fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn rate_window_prunes_old_and_future_stamps() {
        let dir = std::env::temp_dir().join(format!("cumaru-feedback-{}", nonce()));
        let log = dir.join(LOG_FILE);
        let now = 10_000;

        assert!(recent_sends(&log, now).is_empty());

        fs::create_dir_all(&dir).unwrap();
        fs::write(&log, "1\n6401\n9999\njunk\n20000\n").unwrap();
        assert_eq!(recent_sends(&log, now), vec![6401, 9999]);

        record(&log, &recent_sends(&log, now), now).unwrap();
        assert_eq!(fs::read_to_string(&log).unwrap(), "6401\n9999\n10000\n");

        fs::remove_dir_all(&dir).unwrap();
    }
}

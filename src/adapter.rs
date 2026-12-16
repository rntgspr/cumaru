//! Native adapter instruction and session-hook planning without filesystem writes.

use std::collections::BTreeMap;
use std::path::PathBuf;

use clap::ValueEnum;
use serde_json::{Value, json};
use toml_edit::{ArrayOfTables, DocumentMut, Item, Table, value};

#[derive(Clone, Copy, Debug, PartialEq, Eq, ValueEnum)]
pub(crate) enum Adapter {
    None,
    Claude,
    Codex,
    Kimi,
    Opencode,
}

/// Native session payload command owned by Cumaru.
const HOOK: &str = "cumaru hooks session";
/// Retired inline shell session command, still recognized as Cumaru-owned.
const LEGACY_HOOK: &str = "index=.cumaru/disciplines/index.md; [ -f \"$index\" ] && { printf \"\\n## Discipline: %s\\n\\n\" \"$index\"; cat \"$index\"; }; for file in .cumaru/disciplines/*.md; do [ \"$file\" = \"$index\" ] && continue; [ -f \"$file\" ] && { printf \"\\n## Discipline: %s\\n\\n\" \"$file\"; cat \"$file\"; }; done; cumaru tree . 2>/dev/null || true";
const INSTRUCTIONS: [&str; 3] = [
    ".cumaru/index.md",
    ".cumaru/domain.md",
    ".cumaru/disciplines/*.md",
];

/// Reports whether an OpenCode instruction entry is Cumaru-owned under the default or resolved tree.
fn owned_instruction(entry: &str) -> bool {
    INSTRUCTIONS
        .iter()
        .any(|path| entry == *path || entry == crate::config::relocate(path))
}

/// Prefixes a hook command with the tree selector so hooks resolve the same tree without the caller's environment.
fn command(base: &str) -> String {
    match crate::config::root_override().ok().flatten() {
        Some(dir) => format!("{}={dir} {base}", crate::config::ROOT_ENV),
        None => base.to_string(),
    }
}

impl Adapter {
    /// Returns the selected client's native skill directory.
    pub(crate) fn skills(self) -> &'static str {
        match self {
            Self::Claude => ".claude/skills",
            Self::Kimi => ".kimi-code/skills",
            _ => ".agents/skills",
        }
    }

    /// Returns a supported launcher directory; Claude, Codex, and Kimi use skills directly.
    pub(crate) fn commands(self) -> Option<&'static str> {
        match self {
            Self::None => Some(".agents/commands"),
            Self::Opencode => Some(".opencode/commands"),
            _ => None,
        }
    }

    /// Returns a native Markdown instruction path when the client supports it.
    pub(crate) fn instructions(self) -> Option<&'static str> {
        match self {
            Self::None => Some(".agents/AGENTS.md"),
            Self::Claude => Some("CLAUDE.md"),
            Self::Codex => Some("AGENTS.md"),
            Self::Kimi => Some(".kimi-code/AGENTS.md"),
            Self::Opencode => None,
        }
    }

    /// Returns a supported session-start JSON path.
    pub(crate) fn hooks(self) -> Option<&'static str> {
        match self {
            Self::Claude => Some(".claude/settings.json"),
            Self::Codex => Some(".codex/hooks.json"),
            _ => None,
        }
    }
}

/// Produces ordered bootstrap instructions, importing or embedding the installed discipline bodies.
fn block(
    adapter: Adapter,
    created: bool,
    files: &BTreeMap<String, Vec<u8>>,
) -> Result<String, String> {
    let begin = if created {
        "<!-- BEGIN CUMARU-HOOK created -->"
    } else {
        "<!-- BEGIN CUMARU-HOOK -->"
    };
    let mut output = format!(
        "{begin}\n## `.cumaru/` framework\n\nAt every session start, read `.cumaru/index.md`, `.cumaru/domain.md`, `.cumaru/disciplines/index.md`, and every other installed discipline in path order, then run `cumaru tree .`. Load every discipline; strictness controls consideration and applies-when controls application. Prune tree candidates by relevance.\n\n@.cumaru/index.md\n@.cumaru/domain.md\n"
    );
    let mut disciplines: Vec<_> = files
        .keys()
        .filter(|path| {
            path.starts_with("disciplines/")
                && path.ends_with(".md")
                && path[12..].find('/').is_none()
        })
        .collect();
    disciplines.sort_by_key(|path| (path.as_str() != "disciplines/index.md", path.as_str()));

    // Hook-capable adapters receive discipline bodies at session start and a
    // per-prompt digest; the static file keeps only a fallback pointer so a
    // disabled or untrusted hook never leaves the agent without disciplines.
    // Kimi qualifies too even though hooks() is None: its hooks live in the
    // user-global config.toml rather than a project JSON file.
    if adapter.hooks().is_some() || adapter == Adapter::Kimi {
        output.push_str("\nDiscipline bodies arrive through the SessionStart hook and a per-prompt digest of the kernel and discipline summaries (`cumaru hooks prompt`). If either is missing from context, read `.cumaru/disciplines/index.md` and every other `.cumaru/disciplines/*.md` before working.\n");
        disciplines.clear();
    }

    for path in disciplines {
        if adapter == Adapter::Claude {
            output.push_str(&format!("@.cumaru/{path}\n"));
        } else {
            let text = std::str::from_utf8(&files[path]).map_err(|e| e.to_string())?;
            output.push_str(&format!("\n<!-- BEGIN CUMARU-DISCIPLINE .cumaru/{path} -->\nSource: `.cumaru/{path}`\n\n{text}\n<!-- END CUMARU-DISCIPLINE .cumaru/{path} -->\n"));
        }
    }
    output.push_str("<!-- END CUMARU-HOOK -->\n");
    Ok(crate::config::relocate(&output))
}

/// Replaces only complete owned bootstrap blocks while retaining adopter prose and creation provenance.
pub(crate) fn markdown(
    adapter: Adapter,
    existing: Option<&str>,
    files: &BTreeMap<String, Vec<u8>>,
) -> Result<String, String> {
    let new_file = existing.is_none();
    let existing = existing.unwrap_or("# Project instructions\n");
    let mut output = String::new();
    let mut inside = false;
    let mut created = new_file;
    for line in existing.split_inclusive('\n') {
        if line.starts_with("<!-- BEGIN CUMARU-HOOK") {
            if inside {
                return Err("nested Cumaru instruction blocks".into());
            }
            inside = true;
            created |= line.contains("created");
        } else if line.trim_end() == "<!-- END CUMARU-HOOK -->" {
            if !inside {
                return Err("unmatched Cumaru instruction closer".into());
            }
            inside = false;
        } else if !inside {
            output.push_str(line);
        }
    }
    if inside {
        return Err("unclosed Cumaru instruction block".into());
    }
    if !output.ends_with('\n') {
        output.push('\n');
    }
    while output.ends_with("\n\n") {
        output.pop();
    }
    output.push('\n');
    output.push_str(&block(adapter, created, files)?);
    Ok(output)
}

/// Loads an existing JSON object without coercing malformed adopter state.
fn object(existing: Option<&str>) -> Result<Value, String> {
    let value = existing
        .map(serde_json::from_str)
        .transpose()
        .map_err(|e| e.to_string())?
        .unwrap_or_else(|| json!({}));
    if !value.is_object() {
        return Err("adapter config must be a JSON object".into());
    }
    Ok(value)
}

/// Merges the exact OpenCode instruction entries while retaining unrelated values and their order.
pub(crate) fn opencode(existing: Option<&str>) -> Result<String, String> {
    let mut value = object(existing)?;
    if value["instructions"].is_null() {
        value["instructions"] = json!([]);
    }
    let instructions = value["instructions"]
        .as_array_mut()
        .ok_or("OpenCode instructions must be an array")?;
    instructions.retain(|entry| !entry.as_str().is_some_and(owned_instruction));
    instructions.extend(INSTRUCTIONS.map(|entry| Value::String(crate::config::relocate(entry))));
    serde_json::to_string_pretty(&value)
        .map(|text| format!("{text}\n"))
        .map_err(|e| e.to_string())
}

/// Per-prompt kernel and discipline digest command owned by Cumaru.
const PROMPT_HOOK: &str = "cumaru hooks prompt";
/// Retired discipline-only prompt command, still recognized as Cumaru-owned.
const LEGACY_PROMPT_HOOK: &str = "cumaru hooks disciplines";
/// Pre-tool command that redirects whole-file `.cumaru/` reads to `cumaru map` and `cumaru get`.
const PRETOOL_HOOK: &str = "cumaru hooks pretool";
/// Kimi pre-tool command that applies the same read redirect only in projects carrying the Kimi marker.
const KIMI_PRETOOL_HOOK: &str = "cumaru hooks pretool --kimi";
/// Hook events whose Cumaru-owned entries are merged and cleared.
const EVENTS: [&str; 3] = ["SessionStart", "UserPromptSubmit", "PreToolUse"];

/// Strips a valid Cumaru tree-selector prefix from a registered hook command.
fn strip_selector(command: &str) -> &str {
    command
        .strip_prefix(&format!("{}=", crate::config::ROOT_ENV))
        .and_then(|rest| rest.split_once(' '))
        .filter(|(dir, _)| crate::config::valid_root(dir))
        .map_or(command, |(_, base)| base)
}

/// Reports whether a hook command is a current or legacy Cumaru-owned command for `event`.
fn owned(event: &str, command: &str) -> bool {
    let command = strip_selector(command);
    match event {
        "SessionStart" => {
            command == HOOK
                || command == LEGACY_HOOK
                || command == LEGACY_HOOK.replace("cumaru tree", "cuma tree")
                || command == "cumaru tree . 2>/dev/null || true"
        }
        "PreToolUse" => command == PRETOOL_HOOK,
        _ => command == PROMPT_HOOK || command == LEGACY_PROMPT_HOOK,
    }
}

/// Removes owned commands from one event's entries, dropping entries left empty.
fn strip(entries: &mut Vec<Value>, event: &str) -> Result<(), String> {
    for entry in entries.iter_mut() {
        if !entry.is_object() {
            return Err(format!("{event} entries must be objects"));
        }
        let hooks = entry["hooks"]
            .as_array_mut()
            .ok_or(format!("{event} entry hooks must be an array"))?;
        hooks.retain(|hook| {
            !hook["command"]
                .as_str()
                .is_some_and(|command| owned(event, command))
        });
    }
    entries.retain(|entry| !entry["hooks"].as_array().unwrap().is_empty());
    Ok(())
}

/// Merges the Cumaru session, prompt, and pre-tool hooks and preserves other entries, including unrelated hooks sharing an entry.
///
/// Codex context entries disable the provider's context spill threshold so full discipline bodies arrive intact.
pub(crate) fn hooks(existing: Option<&str>, codex: bool) -> Result<String, String> {
    let mut value = object(existing)?;
    if value["hooks"].is_null() {
        value["hooks"] = json!({});
    }
    if !value["hooks"].is_object() {
        return Err("hooks must be a JSON object".into());
    }
    for (event, entry) in [
        (
            "SessionStart",
            json!({"matcher": "startup|resume|clear|compact|fork", "hooks": [{"type": "command", "command": command(HOOK)}]}),
        ),
        (
            "UserPromptSubmit",
            json!({"hooks": [{"type": "command", "command": command(PROMPT_HOOK)}]}),
        ),
        (
            "PreToolUse",
            json!({"matcher": "Bash", "hooks": [{"type": "command", "command": command(PRETOOL_HOOK)}]}),
        ),
    ] {
        if value["hooks"][event].is_null() {
            value["hooks"][event] = json!([]);
        }
        let entries = value["hooks"][event]
            .as_array_mut()
            .ok_or(format!("{event} must be an array"))?;
        strip(entries, event)?;
        let mut entry = entry;
        if codex && event != "PreToolUse" {
            entry["hooks"][0]["additionalContextLimit"] = json!(0);
        }
        entries.push(entry);
    }
    serde_json::to_string_pretty(&value)
        .map(|text| format!("{text}\n"))
        .map_err(|e| e.to_string())
}

/// Project-local marker gating user-wide Kimi hooks to projects with the Kimi adapter installed.
pub(crate) const KIMI_MARKER: &str = ".kimi-code/cumaru-adapter";
/// Kimi session-start command that emits additionalContext only in marked projects.
const KIMI_SESSION_HOOK: &str = "cumaru hooks session --kimi";
/// Kimi per-prompt command that emits additionalContext only in marked projects.
const KIMI_PROMPT_HOOK: &str = "cumaru hooks prompt --kimi";

/// Builds the Cumaru-owned Kimi marker recording the project-local framework tree root.
pub(crate) fn kimi_marker_body() -> Vec<u8> {
    format!(
        "# Cumaru Kimi adapter marker; managed by cumaru install, update, and uninstall.\nroot = {}\n",
        crate::config::cumaru_dir()
    )
    .into_bytes()
}

/// Finds the nearest ancestor with a Kimi marker and returns its project directory and framework root name.
pub(crate) fn kimi_project_root() -> Result<Option<(PathBuf, String)>, String> {
    let cwd = std::env::current_dir().map_err(|error| error.to_string())?;
    let Some(project) = cwd.ancestors().find(|dir| dir.join(KIMI_MARKER).is_file()) else {
        return Ok(None);
    };
    let root = if let Some(dir) = crate::config::root_override()? {
        dir.to_string()
    } else {
        std::fs::read_to_string(project.join(KIMI_MARKER))
            .ok()
            .and_then(|text| {
                text.lines()
                    .filter_map(|line| line.strip_prefix("root = ").map(str::trim))
                    .find(|value| crate::config::valid_root(value))
                    .map(str::to_string)
            })
            .unwrap_or_else(|| crate::config::DEFAULT_DIR.to_string())
    };
    Ok(Some((project.to_path_buf(), root)))
}

/// Resolves the user-level Kimi Code CLI `config.toml` from `KIMI_CODE_HOME` or `HOME`.
pub(crate) fn kimi_config_path() -> Result<PathBuf, String> {
    if let Some(home) = std::env::var_os("KIMI_CODE_HOME").filter(|value| !value.is_empty()) {
        return Ok(PathBuf::from(home).join("config.toml"));
    }
    let home = std::env::var_os("HOME")
        .filter(|value| !value.is_empty())
        .ok_or("cannot locate Kimi config: set KIMI_CODE_HOME or HOME")?;
    Ok(PathBuf::from(home).join(".kimi-code/config.toml"))
}

/// Reports whether a user-level Kimi hook command is Cumaru-owned, including pre-gate registrations.
fn owned_kimi(command: &str) -> bool {
    matches!(
        strip_selector(command),
        KIMI_SESSION_HOOK
            | KIMI_PROMPT_HOOK
            | KIMI_PRETOOL_HOOK
            | PRETOOL_HOOK
            | HOOK
            | PROMPT_HOOK
            | LEGACY_PROMPT_HOOK
    )
}

/// Builds one tree-agnostic Kimi `[[hooks]]` table; each project resolves its own root via the marker.
fn kimi_hook_table(event: &str, matcher: Option<&str>, base: &str) -> Table {
    let mut table = Table::new();
    table["event"] = value(event);
    if let Some(matcher) = matcher {
        table["matcher"] = value(matcher);
    }
    table["command"] = value(base);
    table
}

/// Converts an inline TOML `hooks = [{...}]` array into an array of tables, rejecting non-table entries.
fn inline_hooks_to_tables(array: toml_edit::Array) -> Result<ArrayOfTables, String> {
    let mut tables = ArrayOfTables::new();
    for entry in array {
        let toml_edit::Value::InlineTable(inline) = entry else {
            return Err("Kimi config.toml hooks entries must be tables".into());
        };
        tables.push(inline.into_table());
    }
    Ok(tables)
}

/// Merges the Cumaru session, prompt, and pre-tool hooks into user-level Kimi TOML, preserving unrelated config and comments.
pub(crate) fn kimi_hooks(existing: Option<&str>) -> Result<String, String> {
    let mut doc = existing
        .unwrap_or_default()
        .parse::<DocumentMut>()
        .map_err(|error| format!("invalid Kimi config.toml: {error}"))?;
    let inline = doc
        .get_mut("hooks")
        .and_then(Item::as_array_mut)
        .map(std::mem::take);
    if let Some(array) = inline {
        let tables = inline_hooks_to_tables(array)?;
        doc.remove("hooks");
        doc["hooks"] = Item::ArrayOfTables(tables);
    }
    if doc.get("hooks").is_none() {
        doc["hooks"] = Item::ArrayOfTables(ArrayOfTables::new());
    }
    let hooks = doc["hooks"]
        .as_array_of_tables_mut()
        .ok_or("Kimi config.toml hooks must be an array of tables")?;
    hooks.retain(|table| {
        !table
            .get("command")
            .and_then(|item| item.as_str())
            .is_some_and(owned_kimi)
    });
    hooks.push(kimi_hook_table(
        "SessionStart",
        Some("startup|resume"),
        KIMI_SESSION_HOOK,
    ));
    hooks.push(kimi_hook_table("UserPromptSubmit", None, KIMI_PROMPT_HOOK));
    hooks.push(kimi_hook_table(
        "PreToolUse",
        Some("Bash"),
        KIMI_PRETOOL_HOOK,
    ));
    let mut output = doc.to_string();
    if !output.ends_with('\n') {
        output.push('\n');
    }
    Ok(output)
}

/// Strips only owned instruction blocks or exact JSON entries, rejecting malformed native state.
pub(crate) fn clear(existing: &str, kind: &str) -> Result<String, String> {
    if kind == "markdown" {
        let mut output = String::new();
        let mut inside = None;
        for line in existing.split_inclusive('\n') {
            if line.starts_with("<!-- BEGIN CUMARU-HOOK")
                || line.starts_with("<!-- BEGIN DOT-LLM-HOOK")
            {
                if inside.is_some() {
                    return Err("nested Cumaru instruction blocks".into());
                }
                inside = Some(if line.starts_with("<!-- BEGIN CUMARU-HOOK") {
                    "CUMARU"
                } else {
                    "DOT-LLM"
                });
            } else if ["<!-- END CUMARU-HOOK -->", "<!-- END DOT-LLM-HOOK -->"]
                .contains(&line.trim_end())
            {
                let closer = if line.trim_end() == "<!-- END CUMARU-HOOK -->" {
                    "CUMARU"
                } else {
                    "DOT-LLM"
                };
                if inside != Some(closer) {
                    return Err("unmatched Cumaru instruction closer".into());
                }
                inside = None;
            } else if inside.is_none() {
                output.push_str(line);
            }
        }
        if inside.is_some() {
            return Err("unclosed Cumaru instruction block".into());
        }
        return Ok(output);
    }
    let mut value = object(Some(existing))?;
    let original = value.clone();
    if kind == "opencode" {
        if let Some(instructions) = value.get_mut("instructions") {
            let instructions = instructions
                .as_array_mut()
                .ok_or("OpenCode instructions must be an array")?;
            instructions.retain(|entry| !entry.as_str().is_some_and(owned_instruction));
        }
    } else if let Some(hooks) = value.get_mut("hooks") {
        let hooks = hooks.as_object_mut().ok_or("hooks must be a JSON object")?;
        for event in EVENTS {
            if let Some(entries) = hooks.get_mut(event) {
                let entries = entries
                    .as_array_mut()
                    .ok_or(format!("{event} must be an array"))?;
                strip(entries, event)?;
                if entries.is_empty() {
                    hooks.remove(event);
                }
            }
        }
        if hooks.is_empty() {
            value.as_object_mut().unwrap().remove("hooks");
        }
    }
    if value == original {
        return Ok(existing.into());
    }
    serde_json::to_string_pretty(&value)
        .map(|s| format!("{s}\n"))
        .map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Removes owned entries without touching adopter content and keeps refresh byte-idempotent.
    #[test]
    fn clears_exact_owned_artifacts() {
        let files = BTreeMap::new();
        let instructions = markdown(Adapter::Codex, Some("mine\n"), &files).unwrap();
        assert_eq!(
            markdown(Adapter::Codex, Some(&instructions), &files).unwrap(),
            instructions
        );
        assert!(clear(&instructions, "markdown").unwrap().contains("mine"));
        let legacy = instructions.replace("CUMARU-HOOK", "DOT-LLM-HOOK");
        assert_eq!(
            clear(&legacy, "markdown").unwrap(),
            clear(&instructions, "markdown").unwrap()
        );
        assert!(
            clear(
                "<!-- BEGIN CUMARU-HOOK -->\n<!-- END DOT-LLM-HOOK -->\n",
                "markdown"
            )
            .is_err()
        );
        assert!(
            !clear(&instructions, "markdown")
                .unwrap()
                .contains("CUMARU-HOOK")
        );
        let existing = r#"{"permissions":true,"hooks":{"Stop":[1],"SessionStart":[{"hooks":[{"command":"mine"},{"command":"cumaru tree . 2>/dev/null || true"}]}]}}"#;
        let output = clear(existing, "hooks").unwrap();
        let value: Value = serde_json::from_str(&output).unwrap();
        assert_eq!(value["permissions"], true);
        assert_eq!(value["hooks"]["Stop"], json!([1]));
        assert_eq!(
            value["hooks"]["SessionStart"][0]["hooks"],
            json!([{"command":"mine"}])
        );
        assert_eq!(
            clear("{ \"mine\": true }", "hooks").unwrap(),
            "{ \"mine\": true }"
        );
    }

    /// Protects unrelated instruction/config content and rejects malformed adapter state.
    #[test]
    fn preserves_adopter_surfaces() {
        let files = BTreeMap::from([
            ("disciplines/index.md".into(), b"discipline index".to_vec()),
            ("disciplines/a.md".into(), b"discipline body".to_vec()),
        ]);
        let output = markdown(Adapter::None, Some("My rules\n"), &files).unwrap();
        assert!(output.starts_with("My rules\n"));
        assert!(output.find("discipline index").unwrap() < output.find("discipline body").unwrap());
        assert_eq!(
            markdown(Adapter::None, Some(&output), &files)
                .unwrap()
                .matches("BEGIN CUMARU-HOOK")
                .count(),
            1
        );
        assert!(
            markdown(
                Adapter::Claude,
                Some("<!-- BEGIN CUMARU-HOOK -->\n"),
                &files
            )
            .is_err()
        );
        let value: Value = serde_json::from_str(
            &opencode(Some(
                r#"{"instructions":["mine",".cumaru/domain.md"],"other":true}"#,
            ))
            .unwrap(),
        )
        .unwrap();
        assert_eq!(value["instructions"][0], "mine");
        assert_eq!(value["other"], true);
        assert!(opencode(Some(r#"{"instructions":"bad"}"#)).is_err());
    }

    /// Installs one Bash PreToolUse entry idempotently, without a Codex context limit, and clears it.
    #[test]
    fn merges_pretool_hook() {
        let existing = r#"{"hooks":{"PreToolUse":[{"matcher":"Edit","hooks":[{"type":"command","command":"mine"}]}]}}"#;
        let output = hooks(Some(&hooks(Some(existing), true).unwrap()), true).unwrap();
        let value: Value = serde_json::from_str(&output).unwrap();
        let entries = value["hooks"]["PreToolUse"].as_array().unwrap();

        assert_eq!(entries.len(), 2);
        assert_eq!(entries[1]["matcher"], "Bash");
        assert_eq!(entries[1]["hooks"][0]["command"], PRETOOL_HOOK);
        assert!(
            entries[1]["hooks"][0]
                .get("additionalContextLimit")
                .is_none()
        );

        let cleared: Value = serde_json::from_str(&clear(&output, "hooks").unwrap()).unwrap();
        assert_eq!(cleared["hooks"]["PreToolUse"].as_array().unwrap().len(), 1);
        assert!(cleared["hooks"].get("SessionStart").is_none());
    }

    /// Keeps unrelated hooks while consolidating the owned hook on repeated merges.
    #[test]
    fn merges_session_hooks() {
        let existing = r#"{"permissions":{"allow":["mine"]},"hooks":{"Stop":[1],"SessionStart":[{"matcher":"startup","hooks":[{"type":"command","command":"mine"},{"type":"command","command":"cumaru tree . 2>/dev/null || true"}]}]}}"#;
        let output = hooks(Some(existing), false).unwrap();
        let output = hooks(Some(&output), false).unwrap();
        let value: Value = serde_json::from_str(&output).unwrap();
        assert_eq!(value["hooks"]["SessionStart"].as_array().unwrap().len(), 2);
        assert_eq!(
            value["hooks"]["SessionStart"][0]["hooks"][0]["command"],
            "mine"
        );
        assert_eq!(value["hooks"]["Stop"], json!([1]));
        assert!(hooks(Some(r#"{"hooks":{"SessionStart":"bad"}}"#), false).is_err());

        let legacy = json!({"hooks":{"SessionStart":[{"hooks":[{"command":LEGACY_HOOK.replace("cumaru tree", "cuma tree")}]}]}}).to_string();
        let refreshed = hooks(Some(&legacy), false).unwrap();
        let value: Value = serde_json::from_str(&refreshed).unwrap();
        assert_eq!(value["hooks"]["SessionStart"].as_array().unwrap().len(), 1);
        assert_eq!(
            value["hooks"]["SessionStart"][0]["hooks"][0]["command"],
            HOOK
        );
        let cleared: Value = serde_json::from_str(&clear(&legacy, "hooks").unwrap()).unwrap();
        assert!(cleared.get("hooks").is_none());
    }

    /// Installs one prompt digest hook idempotently and clears it without touching adopter prompt hooks.
    #[test]
    fn merges_prompt_digest_hook() {
        let existing =
            r#"{"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"mine"}]}]}}"#;
        let output = hooks(Some(&hooks(Some(existing), true).unwrap()), true).unwrap();
        let value: Value = serde_json::from_str(&output).unwrap();
        let entries = value["hooks"]["UserPromptSubmit"].as_array().unwrap();
        assert_eq!(entries.len(), 2);
        assert_eq!(entries[0]["hooks"][0]["command"], "mine");
        assert_eq!(entries[1]["hooks"][0]["command"], PROMPT_HOOK);
        assert_eq!(entries[1]["hooks"][0]["additionalContextLimit"], 0);

        let legacy =
            json!({"hooks":{"UserPromptSubmit":[{"hooks":[{"command":LEGACY_PROMPT_HOOK}]}]}})
                .to_string();
        let refreshed: Value = serde_json::from_str(&hooks(Some(&legacy), false).unwrap()).unwrap();
        assert_eq!(
            refreshed["hooks"]["UserPromptSubmit"],
            json!([{"hooks":[{"type":"command","command":PROMPT_HOOK}]}])
        );

        let claude: Value = serde_json::from_str(&hooks(None, false).unwrap()).unwrap();
        assert!(
            claude["hooks"]["SessionStart"][0]["hooks"][0]
                .get("additionalContextLimit")
                .is_none()
        );

        let cleared: Value = serde_json::from_str(&clear(&output, "hooks").unwrap()).unwrap();
        assert_eq!(
            cleared["hooks"]["UserPromptSubmit"],
            json!([{"hooks":[{"type":"command","command":"mine"}]}])
        );
        assert!(cleared["hooks"].get("SessionStart").is_none());
    }

    /// Keeps only a fallback pointer for hook-capable adapters and embeds bodies elsewhere.
    #[test]
    fn hook_adapters_skip_static_bodies() {
        let files = BTreeMap::from([("disciplines/a.md".into(), b"discipline body".to_vec())]);
        for adapter in [Adapter::Claude, Adapter::Codex, Adapter::Kimi] {
            let output = markdown(adapter, None, &files).unwrap();
            assert!(!output.contains("discipline body"));
            assert!(!output.contains("@.cumaru/disciplines/"));
            assert!(output.contains("cumaru hooks prompt"));
        }
        assert!(
            markdown(Adapter::None, None, &files)
                .unwrap()
                .contains("discipline body")
        );
    }

    /// Merges Kimi TOML hooks idempotently, upgrades pre-gate entries, and clears only owned hooks.
    #[test]
    fn merges_and_clears_kimi_toml_hooks() {
        let existing = "# user setting\ndefault_model = \"kimi-code/k3\"\n\n[[hooks]]\nevent = \"Notification\"\ncommand = \"notify-me\"\n\n[[hooks]]\nevent = \"SessionStart\"\ncommand = \"cumaru hooks session\"\n";
        let merged = kimi_hooks(Some(existing)).unwrap();
        assert_eq!(kimi_hooks(Some(&merged)).unwrap(), merged);
        assert!(merged.contains("# user setting"));
        assert!(merged.contains("default_model = \"kimi-code/k3\""));
        assert!(merged.contains("command = \"notify-me\""));
        assert!(merged.contains("matcher = \"startup|resume\""));
        assert!(merged.contains("command = \"cumaru hooks session --kimi\""));
        assert!(merged.contains("command = \"cumaru hooks prompt --kimi\""));
        assert!(merged.contains("command = \"cumaru hooks pretool --kimi\""));
        assert_eq!(merged.matches("[[hooks]]").count(), 4);
        assert!(kimi_hooks(Some("hooks = \"bad\"")).is_err());
        assert!(kimi_hooks(Some("not = [valid")).is_err());

        let inline_empty = kimi_hooks(Some("default_model = \"k3\"\nhooks = []\n")).unwrap();
        assert_eq!(
            inline_empty.matches("[[hooks]]").count(),
            3,
            "{inline_empty}"
        );
        assert!(inline_empty.contains("command = \"cumaru hooks pretool --kimi\""));

        let inline_full = kimi_hooks(Some(
            "hooks = [{ event = \"Notification\", command = \"echo hello\" }]\n",
        ))
        .unwrap();
        assert_eq!(inline_full.matches("[[hooks]]").count(), 4);
        assert!(inline_full.contains("event = \"Notification\""));
        assert!(inline_full.contains("command = \"echo hello\""));
        assert!(kimi_hooks(Some("hooks = [\"bad\"]")).is_err());

        let prefixed = kimi_hooks(Some(
            "[[hooks]]\nevent = \"SessionStart\"\ncommand = \"CUMARU_ROOT=.other cumaru hooks session --kimi\"\n",
        ))
        .unwrap();
        assert_eq!(prefixed.matches("[[hooks]]").count(), 3);
        assert!(!prefixed.contains("CUMARU_ROOT="));

        let ungated = kimi_hooks(Some(
            "[[hooks]]\nevent = \"PreToolUse\"\nmatcher = \"Bash\"\ncommand = \"cumaru hooks pretool\"\n",
        ))
        .unwrap();
        assert_eq!(ungated.matches("[[hooks]]").count(), 3);
        assert!(ungated.contains("command = \"cumaru hooks pretool --kimi\""));
    }
}

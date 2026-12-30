//! Project OpenCode config selection and lossless instruction edits.

use std::{ops::Range, path::Path};

use crate::{adapter::owned_instruction, artifacts};

const DEFAULT_PATH: &str = ".opencode/opencode.json";
pub(crate) const CONFIG_PATHS: [&str; 4] = [
    ".opencode/opencode.jsonc",
    DEFAULT_PATH,
    "opencode.jsonc",
    "opencode.json",
];

#[derive(Debug)]
pub(crate) struct Candidate {
    pub(crate) path: &'static str,
    pub(crate) original: Vec<u8>,
    pub(crate) instructions: Vec<String>,
}

/// Loads every existing project config in priority order, retaining its original bytes.
pub(crate) fn collect(project: &Path) -> Result<Vec<Candidate>, String> {
    let mut candidates = Vec::new();
    for path in CONFIG_PATHS {
        let Some(original) =
            artifacts::read(project, path).map_err(|err| format!("{path}: {err}"))?
        else {
            continue;
        };
        let text = std::str::from_utf8(&original).map_err(|err| format!("{path}: {err}"))?;
        let parsed = parse(text).map_err(|err| format!("{path}: {err}"))?;
        candidates.push(Candidate {
            path,
            instructions: parsed
                .entries
                .into_iter()
                .filter_map(|entry| entry.value)
                .collect(),
            original,
        });
    }
    Ok(candidates)
}

/// Selects the sole owning config, then the first existing config, then the default path.
pub(crate) fn select(
    candidates: &[Candidate],
) -> Result<(&'static str, Option<&Candidate>), String> {
    let owned: Vec<_> = candidates
        .iter()
        .filter(|candidate| {
            candidate
                .instructions
                .iter()
                .any(|entry| owned_instruction(entry))
        })
        .collect();
    let selected = match owned.as_slice() {
        [] => candidates.first(),
        [candidate] => Some(*candidate),
        _ => {
            let paths: Vec<_> = owned.iter().map(|candidate| candidate.path).collect();
            return Err(format!(
                "conflicting OpenCode configs with Cumaru instructions: {}",
                paths.join(", ")
            ));
        }
    };
    Ok((
        selected.map_or(DEFAULT_PATH, |candidate| candidate.path),
        selected,
    ))
}

struct Entry {
    value: Option<String>,
    span: Range<usize>,
    comma: Option<usize>,
}

struct Parsed {
    entries: Vec<Entry>,
    array: Option<Range<usize>>,
    last_member: Option<usize>,
}

/// Records JSON token spans and masks comments and trailing commas for strict JSON validation.
fn tokens(text: &str) -> Result<Vec<Range<usize>>, String> {
    let bytes = text.as_bytes();
    let mut normalized = bytes.to_vec();
    let mut tokens: Vec<Range<usize>> = Vec::new();
    let mut pos = if text.starts_with('\u{feff}') {
        normalized[..3].fill(b' ');
        3
    } else {
        0
    };
    while pos < bytes.len() {
        let start = pos;
        match bytes[pos] {
            b' ' | b'\t' | b'\r' | b'\n' => {
                pos += 1;
                continue;
            }
            b'/' if bytes.get(pos + 1) == Some(&b'/') => {
                while pos < bytes.len() && !matches!(bytes[pos], b'\r' | b'\n') {
                    pos += 1;
                }
                normalized[start..pos].fill(b' ');
                continue;
            }
            b'/' if bytes.get(pos + 1) == Some(&b'*') => {
                pos += 2;
                let end = bytes[pos..]
                    .windows(2)
                    .position(|pair| pair == b"*/")
                    .ok_or("unterminated OpenCode config comment")?;
                pos += end + 2;
                for byte in &mut normalized[start..pos] {
                    if !matches!(*byte, b'\r' | b'\n') {
                        *byte = b' ';
                    }
                }
                continue;
            }
            b'"' => {
                pos += 1;
                loop {
                    match bytes.get(pos) {
                        Some(b'"') => {
                            pos += 1;
                            break;
                        }
                        Some(b'\\') => pos += 2,
                        Some(_) => pos += 1,
                        None => return Err("unterminated OpenCode config string".into()),
                    }
                }
            }
            b'{' | b'[' | b':' | b',' => pos += 1,
            b'}' | b']' => {
                if let [.., previous, comma] = tokens.as_slice()
                    && bytes[comma.start] == b','
                    && !matches!(bytes[previous.start], b'{' | b'[' | b':' | b',')
                {
                    normalized[comma.start] = b' ';
                }
                pos += 1;
            }
            _ => {
                while pos < bytes.len()
                    && !matches!(
                        bytes[pos],
                        b' ' | b'\t'
                            | b'\r'
                            | b'\n'
                            | b'{'
                            | b'}'
                            | b'['
                            | b']'
                            | b','
                            | b':'
                            | b'"'
                            | b'/'
                    )
                {
                    pos += 1;
                }
                if pos == start {
                    return Err("unexpected slash in OpenCode config".into());
                }
            }
        }
        tokens.push(start..pos);
    }

    let value: serde_json::Value =
        serde_json::from_slice(&normalized).map_err(|err| err.to_string())?;
    if !value.is_object() {
        return Err("OpenCode config must be a JSON object".into());
    }
    Ok(tokens)
}

/// Returns the token index after a value in an already validated document.
fn value_end(text: &str, tokens: &[Range<usize>], start: usize) -> usize {
    let symbol = |index: usize| text.as_bytes()[tokens[index].start];
    if !matches!(symbol(start), b'{' | b'[') {
        return start + 1;
    }
    let mut depth = 0;
    for i in start..tokens.len() {
        match symbol(i) {
            b'{' | b'[' => depth += 1,
            b'}' | b']' => {
                depth -= 1;
                if depth == 0 {
                    return i + 1;
                }
            }
            _ => {}
        }
    }
    unreachable!("JSON was validated before scanning spans")
}

/// Locates the top-level instruction array and its editable byte ranges.
fn parse(text: &str) -> Result<Parsed, String> {
    let tokens = tokens(text)?;
    let symbol = |index: usize| text.as_bytes()[tokens[index].start];
    let mut parsed = Parsed {
        entries: Vec::new(),
        array: None,
        last_member: None,
    };
    let mut index = 1;
    while symbol(index) != b'}' {
        let key: String =
            serde_json::from_str(&text[tokens[index].clone()]).map_err(|err| err.to_string())?;
        let start = index + 2;
        let end = value_end(text, &tokens, start);
        parsed.last_member = Some(tokens[end - 1].end);
        if key == "instructions" {
            if parsed.array.is_some() {
                return Err("duplicate OpenCode instructions property".into());
            }
            if symbol(start) != b'[' {
                return Err("OpenCode instructions must be an array".into());
            }
            parsed.array = Some(tokens[start].start..tokens[end - 1].end);
            let mut item = start + 1;
            while item < end - 1 {
                let next = value_end(text, &tokens, item);
                let span = tokens[item].start..tokens[next - 1].end;
                let value = if symbol(item) == b'"' {
                    Some(serde_json::from_str(&text[span.clone()]).map_err(|err| err.to_string())?)
                } else {
                    None
                };
                let comma = (symbol(next) == b',').then_some(tokens[next].start);
                parsed.entries.push(Entry { value, span, comma });
                item = next + usize::from(comma.is_some());
            }
        }
        index = end + usize::from(symbol(end) == b',');
    }
    Ok(parsed)
}

/// Merges desired paths by changing only owned entries, separators, and necessary insertions.
pub(crate) fn merge(existing: Option<&str>, desired: &[String]) -> Result<String, String> {
    let Some(text) = existing else {
        return serde_json::to_string_pretty(&serde_json::json!({"instructions": desired}))
            .map(|output| format!("{output}\n"))
            .map_err(|err| err.to_string());
    };
    let parsed = parse(text)?;
    let Some(array) = parsed.array else {
        if desired.is_empty() {
            return Ok(text.to_owned());
        }
        let entries = serde_json::to_string(desired).map_err(|err| err.to_string())?;
        let (at, prefix) = match parsed.last_member {
            Some(end) => (end, ", "),
            None => (tokens(text)?[0].end, ""),
        };
        let mut output = text.to_owned();
        output.insert_str(at, &format!("{prefix}\"instructions\": {entries}"));
        return Ok(output);
    };

    let mut edits = Vec::new();
    let mut wanted = desired.iter();
    let mut kept = Vec::new();
    for entry in &parsed.entries {
        if !entry.value.as_deref().is_some_and(owned_instruction) {
            kept.push(entry);
        } else if let Some(replacement) = wanted.next() {
            kept.push(entry);
            if entry.value.as_ref() != Some(replacement) {
                let value = serde_json::to_string(replacement).map_err(|err| err.to_string())?;
                edits.push((entry.span.clone(), value));
            }
        } else {
            edits.push((entry.span.clone(), String::new()));
        }
    }

    let trailing = parsed
        .entries
        .last()
        .is_some_and(|entry| entry.comma.is_some());
    let keep_count = kept.len().saturating_sub(usize::from(!trailing));
    let mut preserved = kept
        .iter()
        .take(keep_count)
        .filter_map(|entry| entry.comma)
        .peekable();
    for comma in parsed.entries.iter().filter_map(|entry| entry.comma) {
        if preserved.peek() == Some(&comma) {
            preserved.next();
        } else {
            edits.push((comma..comma + 1, String::new()));
        }
    }

    let remaining: Vec<_> = wanted
        .map(|entry| serde_json::to_string(entry))
        .collect::<Result<_, _>>()
        .map_err(|err| err.to_string())?;
    if !remaining.is_empty() {
        let (at, prefix) = kept
            .last()
            .map_or((array.start + 1, ""), |entry| (entry.span.end, ", "));
        edits.push((at..at, format!("{prefix}{}", remaining.join(", "))));
    }

    edits.sort_unstable_by_key(|(span, _)| (span.start, span.end));
    let mut output = text.to_owned();
    for (span, replacement) in edits.into_iter().rev() {
        output.replace_range(span, &replacement);
    }
    Ok(output)
}

/// Clears only owned entries, retaining the config file and every comment.
pub(crate) fn clear(existing: &str) -> Result<String, String> {
    merge(Some(existing), &[])
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Exercises filesystem priority, exact snapshots, sole ownership, and conflicting owners.
    #[test]
    fn collects_and_selects_configs() {
        let project =
            std::env::temp_dir().join(format!("cumaru-opencode-{}", crate::paths::nonce()));
        std::fs::create_dir_all(project.join(".opencode")).unwrap();
        assert_eq!(select(&collect(&project).unwrap()).unwrap().0, DEFAULT_PATH);
        let adopter = b"{ /* adopter config */ }\r\n";
        for path in CONFIG_PATHS {
            std::fs::write(project.join(path), adopter).unwrap();
        }
        let candidates = collect(&project).unwrap();
        assert_eq!(
            candidates
                .iter()
                .map(|candidate| candidate.path)
                .collect::<Vec<_>>(),
            CONFIG_PATHS
        );
        assert_eq!(select(&candidates).unwrap().1.unwrap().original, adopter);

        let owner = br#"{"instructions":[".cumaru/index.md"]}"#;
        std::fs::write(project.join("opencode.json"), owner).unwrap();
        assert_eq!(
            select(&collect(&project).unwrap()).unwrap().0,
            "opencode.json"
        );
        std::fs::write(project.join(".opencode/opencode.jsonc"), owner).unwrap();
        let conflict = select(&collect(&project).unwrap()).unwrap_err();
        assert!(conflict.ends_with(".opencode/opencode.jsonc, opencode.json"));
        assert_eq!(std::fs::read(project.join("opencode.json")).unwrap(), owner);
        std::fs::remove_dir_all(project).unwrap();
    }

    /// Verifies legacy replacement, idempotence, and byte preservation around owned entries.
    #[test]
    fn edits_only_instruction_spans_and_separators() {
        let text = concat!(
            "\u{feff}{ // top\r\n",
            "  \"providers\": {\"instructions\": [\".cumaru/index.md\",],},\r\n",
            "  \"instruct\\u0069ons\": [\r\n",
            "    \".cumaru/domain.md\", /* 1 */\r\n",
            "    \"https://example.com/a/*b*/\", // keep\r\n",
            "    \".cumaru\\/index.md\",\r\n",
            "    \".cumaru/disciplines/*.md\", // 3\r\n",
            "  ],\r\n",
            "} // end\r\n",
        );
        let desired = [".cumaru/index.md".into(), ".cumaru/domain.md".into()];
        let output = merge(Some(text), &desired).unwrap();
        assert_eq!(
            output,
            text.replace(
                "\".cumaru/domain.md\", /* 1 */",
                "\".cumaru/index.md\", /* 1 */"
            )
            .replace("\".cumaru\\/index.md\",", "\".cumaru/domain.md\",")
            .replace("\".cumaru/disciplines/*.md\",", "")
        );
        assert_eq!(merge(Some(&output), &desired).unwrap(), output);
        let cleared = clear(&output).unwrap();
        assert_eq!(clear(&cleared).unwrap(), cleared);
        assert!(cleared.contains("\"providers\": {\"instructions\": [\".cumaru/index.md\",],}"));
        assert!(cleared.contains("\"https://example.com/a/*b*/\", // keep"));
        assert!(cleared.contains("/* 1 */"));
        assert!(cleared.contains("// 3"));
    }

    /// Exercises additions and removals at each array boundary and before object trivia.
    #[test]
    fn handles_insertion_and_removal_boundaries() {
        let desired = [".cumaru/index.md".into(), ".cumaru/domain.md".into()];
        for text in [
            "{}",
            "{ // empty\n}",
            "{\"model\":\"adopter\" // final\n}",
            "{\"model\":\"adopter\" /* final */,}",
            "{\"instructions\":[/* empty */]}",
            "{\"instructions\":[\"other.md\" // final\n]}",
            "{\"instructions\":[\"other.md\" /* final */,]}",
            "{\"instructions\":[\".cumaru/index.md\",\"other.md\",\".cumaru/domain.md\"]}",
            "{\"instructions\":[\"other.md\",\".cumaru/index.md\"]}",
            "{\"instructions\":[\".cumaru/index.md\",\".cumaru/domain.md\",]}",
        ] {
            let output = merge(Some(text), &desired).unwrap();
            assert_eq!(merge(Some(&output), &desired).unwrap(), output, "{text}");
            let cleared = clear(&output).unwrap();
            assert_eq!(clear(&cleared).unwrap(), cleared, "{text}");
        }
    }

    /// Refuses invalid documents and ambiguous instructions before editing.
    #[test]
    fn rejects_malformed_configs() {
        for text in [
            "",
            "[]",
            "{/*",
            "{,}",
            r#"{"instructions":null}"#,
            r#"{"instructions":[],"instruct\u0069ons":[]}"#,
            r#"{"instructions":[,]}"#,
            r#"{"instructions":["local.md",,]}"#,
            r#"{"instructions":["local.md"]"#,
        ] {
            assert!(clear(text).is_err(), "{text}");
        }
    }
}

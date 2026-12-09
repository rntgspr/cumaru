//! Fixed project configuration shared by CLI commands.
//!
//! The framework tree defaults to `.cumaru` and may be renamed through the
//! `CUMARU_ROOT` environment variable (issue 183). The selector must be one plain
//! path component, so an inherited variable can rename the tree but never move
//! write-capable commands outside the project.

use std::fs;
use std::path::Path;

use serde_json::{Map, Value};
use yaml_rust2::{Yaml, YamlLoader};

use crate::paths::is_symlink;

/// The default framework tree, relative to the project directory.
pub const DEFAULT_DIR: &str = ".cumaru";

/// The environment variable that renames the framework tree.
pub const ROOT_ENV: &str = "CUMARU_ROOT";

/// Validates one `CUMARU_ROOT` value: a single plain component of ASCII letters, digits, `.`, `_`, or `-`.
pub(crate) fn valid_root(value: &str) -> bool {
    !value.is_empty()
        && value != "."
        && value != ".."
        && value.len() <= 255
        && value
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || matches!(byte, b'.' | b'_' | b'-'))
}

/// Reads the selector once; `None` when unset or empty, an error when it is not one safe component.
pub(crate) fn root_override() -> Result<Option<&'static str>, String> {
    static ROOT: std::sync::OnceLock<Result<Option<String>, String>> = std::sync::OnceLock::new();
    ROOT.get_or_init(|| match std::env::var(ROOT_ENV) {
        Err(std::env::VarError::NotPresent) => Ok(None),
        Ok(value) if value.is_empty() => Ok(None),
        Ok(value) if valid_root(&value) => Ok(Some(value)),
        _ => Err(format!(
            "{ROOT_ENV} must be one relative directory name of ASCII letters, digits, '.', '_', or '-'"
        )),
    })
    .as_ref()
    .map(|value| value.as_deref())
    .map_err(Clone::clone)
}

/// The framework tree, relative to the project directory; main validates the selector before any command runs.
pub fn cumaru_dir() -> &'static str {
    root_override().ok().flatten().unwrap_or(DEFAULT_DIR)
}

/// Rewrites `.cumaru/` path text to the resolved tree; unchanged when the selector is unset.
pub(crate) fn relocate(text: &str) -> String {
    match root_override().ok().flatten() {
        Some(dir) => text.replace(".cumaru/", &format!("{dir}/")),
        None => text.to_string(),
    }
}

/// The `/`-terminated tree prefix used to form project-relative paths.
pub(crate) fn dir_prefix() -> String {
    format!("{}/", cumaru_dir())
}

/// The installed configuration file name inside `cumaru_dir()`.
pub const CONFIG_FILE: &str = "config.yaml";

/// Loads and validates the adopter's single-document regular configuration file.
pub(crate) fn load(root: &Path) -> Result<Yaml, String> {
    let config = root.join(CONFIG_FILE);
    if is_symlink(&config) || !config.is_file() {
        return Err("filters require a regular .cumaru/config.yaml".into());
    }

    let text = fs::read_to_string(&config)
        .map_err(|error| format!("cannot read .cumaru/config.yaml: {error}"))?;
    parse(&text)
}

/// Parses one configuration document and applies the private embedded-schema validation gate.
pub(crate) fn parse(text: &str) -> Result<Yaml, String> {
    let mut docs = YamlLoader::load_from_str(text)
        .map_err(|error| format!("cannot parse .cumaru/config.yaml: {error}"))?;
    if docs.len() != 1 {
        return Err("config must contain exactly one YAML document".into());
    }

    let doc = docs.remove(0);
    validate(&doc)?;

    Ok(doc)
}

/// Parses a domain config fetched from main; a same-version document this binary's schema rejects asks for a binary upgrade.
///
/// Version 9 is the only version this binary's schema accepts, so a v9 main config that fails
/// validation is newer than the binary (issue 161). Other versions keep the plain parse error so
/// callers can route them to `cumaru migrate`.
pub(crate) fn parse_remote(text: &str) -> Result<Yaml, String> {
    let doc = parse(text).map_err(|error| {
        let version = YamlLoader::load_from_str(text)
            .ok()
            .and_then(|docs| docs.first().and_then(|doc| doc["version"].as_i64()));
        if version == Some(9) && error.starts_with("invalid ") {
            format!(
                "main domain config is newer than this cumaru binary: it declares version 9 but the embedded schema rejects it. Run `cumaru upgrade`, then retry. Nothing was written.\n{}",
                error.trim_start_matches("invalid .cumaru/config.yaml:\n")
            )
        } else {
            error
        }
    })?;

    // A source wildcard whose leaf tags would also match index.md is a domain defect (issue 172).
    let mut defects = Vec::new();
    index_wildcards(&yaml_to_json(&doc)?["root"], "/root", &mut defects);
    if defects.is_empty() {
        Ok(doc)
    } else {
        Err(format!(
            "invalid source domain config.yaml:\n{}",
            defects.join("\n")
        ))
    }
}

/// Reports file wildcards with non-empty `tags` that also match the literal name `index.md`.
fn index_wildcards(node: &Value, pointer: &str, defects: &mut Vec<String>) {
    let Some(node) = node.as_object() else {
        return;
    };
    for (key, child) in node {
        if ["path", "optional", "framework", "frontmatter", "tags"].contains(&key.as_str()) {
            continue;
        }
        let escaped = key.replace('~', "~0").replace('/', "~1");
        let child_pointer = format!("{pointer}/{escaped}");
        let tagged = child["tags"]
            .as_array()
            .is_some_and(|tags| !tags.is_empty());
        if key.contains('.')
            && key.contains(['*', '?', '['])
            && tagged
            && glob::Pattern::new(key).is_ok_and(|pattern| pattern.matches("index.md"))
        {
            defects.push(format!(
                "  {child_pointer}: wildcard '{key}' under '{pointer}' declares tags but also matches index.md; name index.md explicitly instead"
            ));
        }
        index_wildcards(child, &child_pointer, defects);
    }
}

/// Reports sibling glob selectors that declare one of `path`, `optional`, `framework`, or `tags` with unequal values.
///
/// JSON Schema cannot compare siblings, so this ports the retired jq `wildcard_conflicts` rule (issue 144).
fn wildcard_conflicts(node: &Value, pointer: &str, errors: &mut Vec<String>) {
    const RESERVED: [&str; 5] = ["path", "optional", "framework", "frontmatter", "tags"];
    let Some(node) = node.as_object() else {
        return;
    };
    let children: Vec<(&String, &Value)> = node
        .iter()
        .filter(|(key, _)| !RESERVED.contains(&key.as_str()))
        .collect();
    let globs: Vec<&(&String, &Value)> = children
        .iter()
        .filter(|(key, _)| key.contains(['*', '?', '[']))
        .collect();

    for (index, (left, first)) in globs.iter().enumerate() {
        for (right, second) in &globs[index + 1..] {
            for attribute in ["path", "optional", "framework", "tags"] {
                if let (Some(a), Some(b)) = (first.get(attribute), second.get(attribute))
                    && a != b
                {
                    errors.push(format!(
                        "  {pointer}: wildcard selectors '{left}' and '{right}' declare conflicting {attribute} attributes"
                    ));
                }
            }
        }
    }

    for (key, child) in children {
        let escaped = key.replace('~', "~0").replace('/', "~1");
        wildcard_conflicts(child, &format!("{pointer}/{escaped}"), errors);
    }
}

/// Validates the configuration against the single embedded v9 schema.
fn validate(doc: &Yaml) -> Result<(), String> {
    let schema: Value = serde_json::from_str(include_str!("../schemas/config.schema.json"))
        .map_err(|error| format!("cannot parse embedded config schema: {error}"))?;
    let validator = jsonschema::validator_for(&schema)
        .map_err(|error| format!("cannot compile config schema: {error}"))?;
    let instance = yaml_to_json(doc)?;
    let mut errors: Vec<String> = validator
        .iter_errors(&instance)
        .map(|error| {
            let path = error.instance_path().to_string();

            format!("  {}: {error}", if path.is_empty() { "/" } else { &path })
        })
        .collect();
    wildcard_conflicts(&instance["root"], "/root", &mut errors);

    if errors.is_empty() {
        Ok(())
    } else {
        Err(format!(
            "invalid .cumaru/config.yaml:\n{}",
            errors.join("\n")
        ))
    }
}

/// Converts YAML values to JSON without coercing non-string mapping keys.
pub(crate) fn yaml_to_json(value: &Yaml) -> Result<Value, String> {
    match value {
        Yaml::Null => Ok(Value::Null),
        Yaml::Boolean(value) => Ok(Value::Bool(*value)),
        Yaml::Integer(value) => Ok(Value::from(*value)),
        Yaml::Real(value) => value
            .parse::<f64>()
            .ok()
            .and_then(serde_json::Number::from_f64)
            .map(Value::Number)
            .ok_or_else(|| "config numbers must be finite JSON numbers".into()),
        Yaml::String(value) => Ok(Value::String(value.clone())),
        Yaml::Array(values) => values
            .iter()
            .map(yaml_to_json)
            .collect::<Result<Vec<_>, _>>()
            .map(Value::Array),
        Yaml::Hash(values) => {
            let mut object = Map::new();
            for (key, value) in values {
                let key = key.as_str().ok_or("config mapping keys must be strings")?;
                object.insert(key.to_string(), yaml_to_json(value)?);
            }

            Ok(Value::Object(object))
        }
        _ => Err("config contains an unsupported YAML value".into()),
    }
}

/// Reports a schema-pruned, default-filled v9 candidate without replacing permitted local values.
pub(crate) fn reconcile(text: &str, source: &Yaml) -> Result<(String, Vec<String>), String> {
    let docs = YamlLoader::load_from_str(text).map_err(|e| e.to_string())?;
    if docs.len() != 1 {
        return Err("config must contain exactly one YAML document".into());
    }
    if docs[0]["version"].as_i64() != source["version"].as_i64() {
        return Err("config reconciliation cannot cross versions; use cumaru migrate".into());
    }
    let model: Value = serde_json::from_str(include_str!("../schemas/config.schema.json"))
        .map_err(|e| e.to_string())?;
    let mut candidate = yaml_to_json(&docs[0])?;
    let mut removed = Vec::new();
    prune(&mut candidate, &model, &model, "", &mut removed);
    fill(&mut candidate, &yaml_to_json(source)?);

    let output = serde_json::to_string_pretty(&candidate).map_err(|e| e.to_string())?;
    parse(&output)?;
    Ok((format!("{output}\n"), removed))
}

/// Removes only model-incompatible properties, following local schema references recursively.
fn prune(value: &mut Value, schema: &Value, model: &Value, path: &str, removed: &mut Vec<String>) {
    let schema = schema["$ref"]
        .as_str()
        .and_then(|reference| reference.strip_prefix('#'))
        .and_then(|pointer| model.pointer(pointer))
        .unwrap_or(schema);
    if let Some(object) = value.as_object_mut() {
        if schema.get("properties").is_none() && schema.get("additionalProperties").is_none() {
            return;
        }
        let keys: Vec<_> = object.keys().cloned().collect();
        for key in keys {
            let pointer = format!("{path}/{}", key.replace('~', "~0").replace('/', "~1"));
            let contract = schema["properties"]
                .get(&key)
                .or_else(|| schema.get("additionalProperties").filter(|s| s.is_object()));
            if let Some(contract) = contract {
                prune(
                    object.get_mut(&key).unwrap(),
                    contract,
                    model,
                    &pointer,
                    removed,
                );
            } else if schema["additionalProperties"] != true {
                object.remove(&key);
                removed.push(pointer);
            }
        }
    } else if let Some(array) = value.as_array_mut()
        && let Some(items) = schema.get("items")
    {
        for (index, child) in array.iter_mut().enumerate() {
            prune(child, items, model, &format!("{path}/{index}"), removed);
        }
    }
}

/// Fills missing defaults while preserving scalar/array choices and refined wildcard selectors.
fn fill(local: &mut Value, source: &Value) {
    let (Some(local), Some(source)) = (local.as_object_mut(), source.as_object()) else {
        return;
    };
    for (key, default) in source {
        if let Some(value) = local.get_mut(key) {
            fill(value, default);
        } else {
            let refined = key.contains(['*', '?'])
                && !key.contains('[')
                && glob::Pattern::new(key).is_ok_and(|pattern| {
                    local.keys().any(|candidate| {
                        !["path", "optional", "framework", "frontmatter", "tags"]
                            .contains(&candidate.as_str())
                            && pattern.matches_with(
                                candidate,
                                glob::MatchOptions {
                                    case_sensitive: true,
                                    require_literal_separator: true,
                                    require_literal_leading_dot: true,
                                },
                            )
                    })
                });
            if !refined {
                local.insert(key.clone(), default.clone());
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Prunes unknown properties, fills missing defaults, and blocks invalid permitted local values.
    #[test]
    fn reconciles_without_overwriting_local_choices() {
        let source = parse(include_str!("../domains/__base/config.yaml")).unwrap();
        let mut local = yaml_to_json(&source).unwrap();
        local["extra"] = Value::Bool(true);
        local["meta"]["targets"]["values"] = serde_json::json!(["mine"]);
        local.as_object_mut().unwrap().remove("rules");
        let (candidate, removed) = reconcile(&local.to_string(), &source).unwrap();
        assert_eq!(removed, vec!["/extra"]);
        let candidate = parse(&candidate).unwrap();
        assert_eq!(
            candidate["meta"]["targets"]["values"][0].as_str(),
            Some("mine")
        );
        assert!(candidate["rules"].as_hash().is_some());
        local["meta"]["targets"]["values"] = serde_json::json!("bad");
        assert!(reconcile(&local.to_string(), &source).is_err());
    }

    /// Rejects conflicting sibling wildcards and accepts equal, literal, cross-node, and shipped selectors (issue 144).
    #[test]
    fn checks_sibling_wildcard_conflicts() {
        let base = include_str!("../domains/__base/config.yaml");
        let with = |extra: &str| base.replace("root:\n", &format!("root:\n{extra}"));

        let conflict = parse(&with(
            "  area:\n    '*.md': {framework: true}\n    '[a-z]*.md': {framework: false}\n",
        ))
        .unwrap_err();
        assert!(
            conflict.contains("/root/area: wildcard selectors '*.md' and '[a-z]*.md' declare conflicting framework attributes"),
            "{conflict}"
        );

        for ok in [
            "  area:\n    '*.md': {framework: true}\n    '[a-z]*.md': {framework: true}\n",
            "  area:\n    '*.md': {framework: true}\n    a.md: {framework: false}\n",
            "  area:\n    '*.md': {framework: true}\n  other:\n    '*.md': {framework: false}\n",
            "  area:\n    '*.md': {framework: true}\n    '[a-z]*.md': {tags: [reference]}\n",
        ] {
            assert!(parse(&with(ok)).is_ok(), "{ok}");
        }

        for entry in std::fs::read_dir("domains").unwrap() {
            let config = entry.unwrap().path().join("config.yaml");
            let text = std::fs::read_to_string(&config).unwrap();
            assert!(parse(&text).is_ok(), "{}", config.display());
        }
    }

    /// Rejects a tagged source wildcard matching index.md and accepts untagged or literal index selectors (issue 172).
    #[test]
    fn rejects_tagged_source_wildcards_matching_index() {
        let base = include_str!("../domains/__base/config.yaml");
        let with = |extra: &str| base.replace("root:\n", &format!("root:\n{extra}"));

        let error = parse_remote(&with("  area:\n    '*.md': {tags: [reference]}\n")).unwrap_err();
        assert!(
            error.contains("/root/area/*.md: wildcard '*.md' under '/root/area'"),
            "{error}"
        );
        assert!(!error.contains("cumaru upgrade"), "{error}");

        for ok in [
            "  area:\n    '*.md': {framework: true}\n",
            "  area:\n    index.md: {tags: [reference]}\n",
            "  area:\n    '[a-h]*.md': {tags: [reference]}\n",
        ] {
            assert!(parse_remote(&with(ok)).is_ok(), "{ok}");
        }

        for entry in std::fs::read_dir("domains").unwrap() {
            let config = entry.unwrap().path().join("config.yaml");
            let text = std::fs::read_to_string(&config).unwrap();
            assert!(parse_remote(&text).is_ok(), "{}", config.display());
        }
    }

    /// Accepts the shipped v9 base configuration against the active schema.
    #[test]
    fn accepts_shipped_config() {
        let docs =
            YamlLoader::load_from_str(include_str!("../domains/__base/config.yaml")).unwrap();

        assert!(validate(&docs[0]).is_ok());
    }

    /// Reports all schema violations rather than stopping at the first one.
    #[test]
    fn reports_multiple_schema_errors() {
        let mut docs =
            YamlLoader::load_from_str(include_str!("../domains/__base/config.yaml")).unwrap();
        let Yaml::Hash(config) = &mut docs[0] else {
            panic!("the shipped config must be a mapping");
        };
        config.remove(&Yaml::String("meta".into()));
        config.insert(Yaml::String("domain".into()), Yaml::Integer(42));
        config.insert(Yaml::String("unknown".into()), Yaml::Boolean(true));

        let error = validate(&docs[0]).unwrap_err();

        assert!(error.contains("meta"), "{error}");
        assert!(error.contains("/domain"), "{error}");
        assert!(error.contains("unknown"), "{error}");
    }

    /// Rejects invalid nested properties and unsupported configuration versions.
    #[test]
    fn rejects_nested_type_and_unsupported_version() {
        let mut docs =
            YamlLoader::load_from_str(include_str!("../domains/__base/config.yaml")).unwrap();
        let Yaml::Hash(config) = &mut docs[0] else {
            panic!("the shipped config must be a mapping");
        };
        config.insert(Yaml::String("version".into()), Yaml::Integer(10));
        config.insert(Yaml::String("root".into()), Yaml::String("invalid".into()));

        let error = validate(&docs[0]).unwrap_err();

        assert!(error.contains("/version"), "{error}");
        assert!(error.contains("/root"), "{error}");
    }
}

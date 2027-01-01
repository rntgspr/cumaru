---
name: agent-adapters-specification
description: "Current contract for selecting, installing, validating, and switching Cumaru agent adapters."
type: project
status: implemented
version: 9
---

# Agent adapters specification

## Purpose

Agent adapters expose one installed Cumaru domain through each supported
client's native instructions, skills, commands, and session-hook surfaces.
They are explicit stateless command targets and may coexist; config does not
select or persist an active adapter.

The [native installer](rust.md#project-installation) and
[update](rust.md#native-project-update) record the detailed adapter publication
and refresh execution. Claude, Codex, and Kimi use skills directly and receive no
separate command files.

## Public surface

```text
cumaru install [agent <none|claude|codex|kimi|opencode>]
cumaru update agent <none|claude|codex|kimi|opencode> [--prose|--skip-prose] [--with <skill>]... [--apply]
cumaru update agent [<agent>] --clear
cumaru uninstall [-y|--yes]
cumaru hooks session|prompt [--kimi]
cumaru hooks pretool
```

## Invariants

1. An omitted adapter argument selects the generic adapter. Adapter choice is
   never persisted in config.
2. Install and update use the explicit adapter argument, doctor discovers
   complete instruction sets, and uninstall removes every Cumaru-owned adapter
   surface without consulting config.
3. Bootstrap order is kernel, domain, the discipline index, every remaining
   installed discipline, then the root `cumaru tree .` projection where a
   SessionStart hook is supported. Hook-capable adapters also receive a
   per-prompt discipline digest through `UserPromptSubmit`.
4. Cumaru merges or removes only its owned adapter artifacts; adopter-owned
   instructions, hooks, skills, commands, and configuration remain intact.
5. Generic and OpenCode commands forward `$ARGUMENTS` to a required namesake
   skill. The command contains no workflow recipe, and source validation rejects
   command-without-skill packages before adapter writes. Claude, Codex, and Kimi
   invoke skills directly; legacy Claude commands under
   `.claude/commands/cumaru/` remain Cumaru-owned for clear and uninstall.
6. Kimi Code CLI loads hooks only from user-level `$KIMI_CODE_HOME/config.toml`
   (default `~/.kimi-code/config.toml`). Kimi install/apply merges three owned,
   tree-agnostic `[[hooks]]` tables (normalizing inline `hooks = [...]` arrays)
   while preserving unrelated TOML values, comments, and hooks. Execution is
   gated by the project-local marker `.kimi-code/cumaru-adapter`, which records
   `root = <dir>` from `CUMARU_ROOT` or `.cumaru`; with `--kimi`, all three
   hooks are no-ops outside a marked project and otherwise resolve the tree from
   the environment first, then the marker, never from a global prefix. Kimi
   writes instructions only to `.kimi-code/AGENTS.md` and never edits the root
   `AGENTS.md`. Clear and uninstall strip only the project's marker and Kimi
   artifacts and **retain the shared global `[[hooks]]`** so other marked
   projects keep working; when a root `AGENTS.md` exists and was not modified in
   the same run, clear/uninstall reports on stderr that it was left untouched.

## Adapter matrix

| Adapter target | Instructions | Skills | Commands | Hooks |
|---|---|---|---|---|
| generic (`none`) | `.agents/AGENTS.md` | `.agents/skills/cumaru-*` | `.agents/commands/cumaru/` | none |
| `claude` | `CLAUDE.md` | `.claude/skills/cumaru-*` | none | `.claude/settings.json` |
| `codex` | `AGENTS.md` | `.agents/skills/cumaru-*` | none | `.codex/hooks.json` |
| `kimi` | `.kimi-code/AGENTS.md` | `.kimi-code/skills/cumaru-*` | none | `$KIMI_CODE_HOME/config.toml` (`~/.kimi-code/config.toml`) |
| `opencode` (V2) | Project `opencode.json(c)` `instructions` | `.opencode/skills/cumaru-*` | `.opencode/commands/cumaru/` | `.opencode/plugins/cumaru-context/index.js` |

## OpenCode V2

1. Install and refresh inspect `.opencode/opencode.jsonc`, `.opencode/opencode.json`,
   `opencode.jsonc`, and `opencode.json`, in that priority order. Reuse the sole
   config with exact owned instructions if present; fail before writes and
   name the conflicts if multiple files contain owned instructions. If none
   owns them, use the first existing candidate or create `.opencode/opencode.json`.
2. Merge kernel, domain, and `.opencode/cumaru-context.md` entries in that order,
   replacing recognized legacy entries (including the discipline glob).
   Preserve unrelated settings, entry order, comments, and JSONC outside the
   localized edit. Clear and uninstall strip exact owned entries from every
   project candidate, keeping the config files even when no instructions remain.
3. Generate the fallback and plugin entrypoint for native auto-discovery,
   without a `plugins` config entry. At V2 `context` model dispatch, run
   `cumaru hooks session` and `cumaru hooks prompt` in parallel from the root
   derived from the plugin entrypoint, using the installed `CUMARU_ROOT` value.
   The executable must be on the OpenCode server process's `PATH`; rebuilding
   or upgrading it does not refresh the project adapter files.
   Append nonempty stdout to model system context in that order without
   modifying stored messages. This runs on every conversation request,
   including tool continuations, not auxiliary requests such as titles.
   Each subprocess has a two-second timeout and a 65,536/32,768-byte output
   budget respectively. For a missing payload, the generated fallback directs
   the agent to run `cumaru hooks session` or `cumaru hooks prompt` from the
   project root, with `CUMARU_ROOT=<name>` prefixed for a renamed tree.
   The fallback does not direct the agent to read installed files directly.
4. Refresh warns about shared Cumaru skills in `.agents/skills/` and leaves
   them intact. Removing them requires confirming that no other adapter needs
   them and explicit user approval. Explicit OpenCode clear never removes those
   copies; all-adapter clear and uninstall can remove them as Generic/Codex
   artifacts. Cleanup removes only marked generated context files.
5. OpenCode launchers use `/cumaru/<name>`. Doctor checks exact ordered owned
   entries and generated file contents; it does not run the plugin.

### Targeted read and search guard

The [CLI-only skill contract](skill-cli-contracts.md#review-coverage) applies to
agent reads and searches of the installed tree in an adopter, including known
paths. It does not alter adapter-managed context delivery, native skills, or
ordinary access to project files outside the tree. External source indexing
requires an explicit [`meta.context.source`](../../docs/context.md#scopes)
selection and does not extend the guard to those files.

The [V2 `permission.evaluate` hook](https://opencode.ai/docs/build/plugins/server#permissions-1)
acts only on tool-sourced events. Explicit configured denies are final;
the plugin also leaves an incoming `deny` untouched. It sets `deny` before
execution for these matches:

| Action | Match |
|---|---|
| `read` | Any path in `resources` at or below the installed tree. |
| `grep`, `glob` | `metadata.path` at or below the installed tree; `resources` is not the search location. |
| `shell` | A simple `rg` invocation with a positional pattern followed by one or more literal paths, at least one at or below the tree. Recognition allows a limited set of leading flags and an optional `--`. |

The comparison normalizes paths lexically and requires an exact root match
or a descendant at a directory boundary. Relative paths resolve from the
project root. Shell permission events expose command text but not the shell's
working directory, so the `rg` check does not infer a per-call workdir.
The denial is a tool error with CLI guidance (including the renamed-root
prefix when applicable), not a system-context addition.

Other shell calls with the installed root followed by `/` in their command
text still go through the existing `cumaru hooks pretool` Markdown reader
check (`cat`, `head`, `tail`, and non-in-place `sed`). It runs from the same
project with the same root selector, a two-second timeout, and an 8,192-byte
output budget. Only valid deny output with a nonempty reason changes the
permission decision. No match or hook failure leaves it unchanged.

This is a targeted workflow guard. It does not resolve aliases such as
symlinks, inspect broad search results, or interpret arbitrary shell syntax.
It is not a filesystem sandbox.

## Inputs and ownership

| Input or surface | Owner | Contract |
|---|---|---|
| Adapter command argument | user | Explicit target for install, refresh, or scoped clear; never persisted in config. |
| `.cumaru/index.md`, `.cumaru/domain.md` | framework | Eager bootstrap instructions in this order. |
| `.cumaru/disciplines/*.md` | framework/domain | Every installed body loads eagerly; `applies-when` gates use, not loading. |
| Marked instruction blocks and exact OpenCode entries | framework | Deterministically installed, refreshed, and removed. |
| Native files outside Cumaru-owned entries | adopter | Preserved during merge, switch, update, and uninstall. |

## Execution

### Preflight

1. Validate the explicit adapter name, `.cumaru/config.yaml`, its domain and
   version agreement with main, and the installed discipline index.
2. Resolve the complete expected skills, supported commands, instructions, and
   canonical hook shape, and require unchanged original bytes for every
   native merge, before mutation. Malformed adopter JSON or instruction blocks
   fail before writes.

### Preview

1. `cumaru update agent <name>` reports add/replace/remove classifications for
   the target surfaces.
2. It creates no staging tree, lock, config write, or adapter mutation.

### Apply

1. Replace and prune only Cumaru-owned skill and command namespaces for the
   selected adapter.
2. Merge target instructions and supported hooks, preserving unrelated native
   entries; do not write adapter selection into config.
3. Run the native doctor inspection in quiet mode after mutation. An existing
   Git work tree must provide a clean committed recovery boundary; a non-Git
   project proceeds with a warning and no Git recovery point.

## Bootstrap order

1. Load `.cumaru/index.md` as the framework kernel.
2. Load `.cumaru/domain.md` for pillars, roles, and discipline triggers.
3. Load every regular `.cumaru/disciplines/*.md` body.
4. On Claude and Codex, SessionStart runs `cumaru hooks session`, which emits
   the required discipline index, every body, and the captured
   `cumaru tree .` projection as one payload within a 65536-byte budget;
   Codex entries set `additionalContextLimit: 0`. `UserPromptSubmit` runs
   `cumaru hooks prompt` before every prompt: the kernel `summary:` line, then
   the discipline digest. Their static instruction
   block imports kernel and domain only and points to `cumaru hooks session`
   and `cumaru hooks prompt` if their context is missing. Generic uses static
   instructions; [OpenCode V2](#opencode-v2) injects both payloads at model dispatch.

The universal `cumaru-role` skill repeats kernel, domain, discipline-index,
remaining-discipline, and root-candidate order before loading the requested
role. It changes context only and never writes active-role state.

The canonical hooks are exactly one Cumaru SessionStart entry, matcher
`startup|resume|clear|compact|fork`, type `command`, and `cumaru hooks session`
(the retired inline shell command is still recognized as owned),
plus exactly one matcherless `UserPromptSubmit` entry running
`cumaru hooks prompt` (the retired `cumaru hooks disciplines` command is still
recognized as owned and replaced), plus exactly one `PreToolUse` entry, matcher
`Bash`, running `cumaru hooks pretool`, which denies shell reads of `.cumaru/`
Markdown through `hookSpecificOutput.permissionDecision: "deny"` and points to
`cumaru map` and `cumaru get` ([`docs/agent-adapters.md`](../../docs/agent-adapters.md)). Other hook events and adopter entries survive
merges and uninstall.

Kimi registers the same three events as `[[hooks]]` tables in user-level
`config.toml`: `SessionStart` with matcher `startup|resume` running
`cumaru hooks session --kimi`, matcherless `UserPromptSubmit` running
`cumaru hooks prompt --kimi`, and `PreToolUse` with matcher `Bash` running
`cumaru hooks pretool --kimi`. With `--kimi`, all three payloads require
`.kimi-code/cumaru-adapter` in the working directory; the session and prompt
payloads are emitted as `hookSpecificOutput.additionalContext` JSON and the
pre-tool payload only denies reads in marked projects. The global registration
is shared by every marked project on the machine; clear and uninstall never
remove the shared Cumaru tables, which stay inert without a project marker and
can be deleted manually when no project uses the Kimi adapter.

## Failure contract

| Condition | Status | Mutation |
|---|---:|---|
| Unknown adapter or malformed invocation | `2` | none |
| Invalid config/source or adapter state | `1` | none |
| Post-mutation doctor rejection | `1` | mutation remains for Git review/restoration |
| Write failure | `1` | partial mutation possible; restore from Git history |

## Transaction and recovery

Agent apply uses the project-local update boundary: conditional Git recovery
check, direct managed-surface mutation, and post-mutation doctor. Cumaru creates
no project-local lock, staging, private backup, or recovery directory; this is
not one filesystem-wide atomic operation.

## Implementation map

| Artifact | Responsibility |
|---|---|
| [`../../src/adapter.rs`](../../src/adapter.rs) | Adapter paths, ordered instruction blocks, OpenCode entries, and owned hook merge/cleanup. |
| [`../../src/artifacts.rs`](../../src/artifacts.rs) | Owned skill/command namespaces, clear planning, exact JSON merges, and direct publication. |
| [`../../src/opencode_config.rs`](../../src/opencode_config.rs) | Project config selection and localized JSON/JSONC edits. |
| [`../../src/opencode-plugin.js`](../../src/opencode-plugin.js) | OpenCode V2 model-dispatch context and targeted read/search permission guard. |
| [`../../src/commands/install.rs`](../../src/commands/install.rs) | Project install and initial adapter materialization. |
| [`../../src/commands/update.rs`](../../src/commands/update.rs) | Preview, conditional Git recovery check, direct adapter mutation, clear, and postcheck. |
| [`../../src/commands/uninstall.rs`](../../src/commands/uninstall.rs) | Removal of every Cumaru-owned adapter artifact. |
| [`../../src/commands/hooks.rs`](../../src/commands/hooks.rs) | Session, prompt-digest, and pre-tool hook payloads. |
| [`../../src/commands/doctor.rs`](../../src/commands/doctor.rs) | Installed instruction-set discovery. |

## Principal methods

| Method | Contract |
|---|---|
| `adapter::markdown` | Merge canonical eager bootstrap content into a Markdown instruction file without replacing adopter content. |
| `artifacts::plan_opencode` | Plan lossless config selection and edits plus generated context files, or strip exact owned entries and files during cleanup. |
| `adapter::hooks` | Merge the canonical SessionStart, UserPromptSubmit, and PreToolUse entries, replacing recognized retired commands. |
| `adapter::clear` | Remove only exact Cumaru-owned instruction and hook entries. |
| `artifacts::clear_plan` | Plan removal of the managed footprint for one adapter. |
| `doctor::instruction_issues` | Require at least one complete current instruction set. |

## Regression coverage

| Test | Covered behavior |
|---|---|
| `src/adapter.rs` unit tests | Exact owned clear, adopter-surface preservation, session/prompt/pre-tool hook merges, and hook adapters skipping static bodies. |
| [`../../tests/native/lifecycle_spec.sh`](../../tests/native/lifecycle_spec.sh) | Four stateless adapters through install/uninstall, offline clear, integration refresh, repeated refresh idempotence, and dirty-Git refusal. |
| [`../../tests/native/kimi_adapter_spec.sh`](../../tests/native/kimi_adapter_spec.sh) | Kimi project surfaces, user-wide TOML merge/clear/uninstall preservation, preview and refresh idempotence, project marker gating, and PreToolUse denial. |
| [`../../tests/native/opencode_adapter_spec.sh`](../../tests/native/opencode_adapter_spec.sh) | Native skills and plugin files, config conflicts, JSONC preservation, and shared-skill warning and retention. |
| [`../../tests/opencode-plugin.test.mjs`](../../tests/opencode-plugin.test.mjs) | Stubbed hooks: payload order and unchanged messages, absent/failed hook output, native and shell target matching, legacy pretool, and passthrough. Does not test OpenCode discovery. |
| [`../../tests/opencode-runtime.test.mjs`](../../tests/opencode-runtime.test.mjs) | Opt-in OpenCode 2.6.4 runtime with a scripted loopback provider and disposable projects: context delivery, targeted denials, and continued CLI and source access with default and renamed roots. |
| `src/commands/doctor.rs` unit tests | Instruction-set health diagnostics. |

Remaining adapter matrices are tracked in the
[native regression inventory](../../tests/native/README.md).

## Verification

The OpenCode 2.6.4 runtime regression installs the working-tree adapter in
isolated projects with `.cumaru/` and `.knowledge/` roots. With a scripted
loopback provider, both full hook payloads reached all 12 conversation requests
per root exactly once and in order. Targeted `read`, `grep`, `glob`, and simple
`rg` were denied with CLI guidance before returning fixture paths or content.
The legacy `cat` redirect still denied; CLI navigation and ordinary source
access succeeded, and source ranking required opt-in.

```bash
cargo test --locked
bash tests/run.sh
node --test tests/opencode-plugin.test.mjs
```

The runtime regression is opt-in and needs `rg` and OpenCode 2.6.4 on `PATH`.
Use `OPENCODE_TEST_BINARY` to select another binary path for that version, or
`CUMARU_TEST_BINARY` to select a built CLI instead of the default debug build.

```bash
cargo build --locked
CUMARU_TEST_OPENCODE_RUNTIME=1 node --test tests/opencode-runtime.test.mjs
```

The scripted provider verifies delivery and vetoes independently of model
behavior. A successful explicit role launch does not establish spontaneous
retrieval or skill precedence when native and shared copies coexist. The
[LLM bench](testing.md#llm-comprehension-bench) measures model choices separately.

## References

- [`../../docs/agent-adapters.md`](../../docs/agent-adapters.md)
- [`../../docs/install.md`](../../docs/install.md)
- [`../../docs/update.md`](../../docs/update.md)
- [`architecture.md`](architecture.md)
- [`disciplines.md`](disciplines.md)

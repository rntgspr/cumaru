# Agent adapters

Cumaru does not persist an active agent in `.cumaru/config.yaml`. Agent
artifacts are addressed explicitly by each update command.

## Artifact matrix

| Adapter | Instructions | Skills | Commands | Hooks or plugin |
|---|---|---|---|---|
| `none` | `.agents/AGENTS.md` | `.agents/skills/cumaru-*` | `.agents/commands/cumaru/` | none |
| `claude` | `CLAUDE.md` | `.claude/skills/cumaru-*` | Native skills; no project command directory | `.claude/settings.json` |
| `codex` | `AGENTS.md` | `.agents/skills/cumaru-*` | Native skills; no project command directory | `.codex/hooks.json` |
| `kimi` | `.kimi-code/AGENTS.md` | `.kimi-code/skills/cumaru-*` | Native skills (`/skill:cumaru-*`); no project command directory | `$KIMI_CODE_HOME/config.toml` (default `~/.kimi-code/config.toml`) |
| `opencode` (V2) | Project `opencode.json(c)` `instructions` | `.opencode/skills/cumaru-*` | `.opencode/commands/cumaru/` | `.opencode/plugins/cumaru-context/index.js` |

Adapters may coexist. `doctor` checks for at least one complete instruction
set; it does not execute hooks or verify runtime delivery.

Every shipped slash command is a thin launcher for a required namesake skill:
`commands/cumaru/<name>.md` forwards `$ARGUMENTS` to
`skills/cumaru-<name>/SKILL.md`. The skill is the only workflow source. Source
domain validation rejects commands without that skill before install or update.
Generic and OpenCode receive the same launcher content in their command
directories; Claude, Codex, and Kimi invoke the skills directly.

## Context bootstrap

Every adapter enters the framework in the same order: the kernel `index.md`,
then `domain.md`, `disciplines/index.md`, every other installed execution
discipline, then the root candidate projection. Every discipline is loaded;
`strictness` controls required consideration and `applies-when` controls
application. Missing strictness is invalid and treated as `0/10`.

Invoking the universal `cumaru-role` skill repeats that same ordered bootstrap
before loading the requested role: use `cumaru get` for the kernel, domain,
discipline index, and remaining regular disciplines in C-locale path order,
then `cumaru tree . --rows` for root candidates. If the disciplines exceed
[`get`'s per-call budget](get.md#failures), split the calls without changing
read order. Role reload changes context only and never writes active-role state.

1. **`.cumaru/index.md`, `.cumaru/domain.md`, and `.cumaru/disciplines/*.md`**
   load eagerly, with the discipline index before discipline bodies where the
   adapter exposes deterministic file order. Claude, Codex, and Kimi, which have hooks, keep only a
   fallback to `cumaru hooks session` and `cumaru hooks prompt` in the managed
   `CUMARU-HOOK`; Generic receives the discipline bodies inside it. [OpenCode V2](#opencode-v2) uses a context
   plugin with static fallback instructions. `domain.md` must be eager because
   it carries the pillars, roles, and the execution-discipline
   trigger table — a `depends-on` alone is a prunable signal, not a guarantee.
2. **The SessionStart projection** emits the discipline index, every remaining
   discipline body, then `cumaru tree .` projects the root's current candidates and summaries. This
   guarantees the discipline content for adapters with a session hook instead
   of relying only on static import expansion.
3. **The per-prompt digest** runs `cumaru hooks prompt` before every
   prompt: one line with the kernel `summary:` from `.cumaru/index.md`, then one line per installed discipline with its strictness, actionable
   `summary`, and path, so the rules stay in view as the conversation grows.
   It reads only local files, prints nothing outside an installation, and on
   invalid metadata or budget overflow prints a single diagnostic line.
4. **The shell read redirect** uses `cumaru hooks pretool` on supported shell
   tool calls. When it recognizes `cat`, `head`, `tail`, or non-in-place `sed`
   targeting Markdown in the installed tree, it denies the call with guidance
   to use [`cumaru map`](map.md) and [`cumaru get`](get.md). The native hook
   passes other commands, malformed input, and non-shell tools through. It
   always exits 0 and waits at most two seconds for stdin; on a terminal it
   prints a usage line to stderr. [OpenCode V2](#opencode-v2) uses this hook
   alongside targeted native reads and searches.

Where the client has a session-start event, Cumaru registers the projection as
a hook so it runs exactly once per context, independent of model judgment:

```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup|resume|clear|compact|fork",
        "hooks": [
          { "type": "command", "command": "cumaru hooks session" }
        ]
      }
    ],
    "UserPromptSubmit": [
      { "hooks": [{ "type": "command", "command": "cumaru hooks prompt" }] }
    ],
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [{ "type": "command", "command": "cumaru hooks pretool" }]
      }
    ]
  }
}
```

Claude and Codex share this shape; Codex context entries also set
`"additionalContextLimit": 0` so full discipline bodies are not spilled. Both
commands are native, offline, validate the complete set before printing, emit a
single diagnostic line on failure, and always exit 0. The matcher covers every point where a
context is created or re-created; the command is silenced and forced to succeed
because a failing hook must never disturb a session. Codex also accepts the
equivalent inline `[hooks]` table in `.codex/config.toml`; Cumaru writes
`hooks.json`.

Registration is a **merge**: an existing `settings.json` or `hooks.json` keeps
its own keys, its other hook events, and its own entries under each event.
Re-applying is idempotent. `uninstall` removes only the `SessionStart`,
`UserPromptSubmit`, and `PreToolUse` entries whose commands are Cumaru's,
preserves unrelated hooks, and deletes the file only when nothing else remains
in it.

The generic adapter relies on ordered instruction prose. [OpenCode V2](#opencode-v2)
uses model-dispatch context rather than the events above.

### Kimi Code CLI hooks (user-wide config, project-gated)

Kimi Code CLI discovers project skills in `.kimi-code/skills/` and project
instructions in `.kimi-code/AGENTS.md`, but it loads hook rules **only** from the
user-level `$KIMI_CODE_HOME/config.toml` (default `~/.kimi-code/config.toml`),
never from a project file. Cumaru writes the Kimi bootstrap block to
`.kimi-code/AGENTS.md` and **never edits or removes the root `AGENTS.md`**, so
Codex and Kimi can coexist in the same project without overwriting each other's
instructions. Installing or refreshing the `kimi` adapter merges three
`[[hooks]]` tables into the global TOML file (existing inline `hooks = [...]`
arrays are preserved and normalized):

```toml
[[hooks]]
event = "SessionStart"
matcher = "startup|resume"
command = "cumaru hooks session --kimi"

[[hooks]]
event = "UserPromptSubmit"
command = "cumaru hooks prompt --kimi"

[[hooks]]
event = "PreToolUse"
matcher = "Bash"
command = "cumaru hooks pretool --kimi"
```

- **Preservation:** the merge edits `[[hooks]]` through a TOML document parser,
  keeping your comments, model/provider settings, and unrelated hook rules
  intact. Re-applying is idempotent. Malformed TOML fails before any project
  file is written.
- **Project gate and per-project root:** Kimi install/apply writes the marker
  `.kimi-code/cumaru-adapter`, recording that project's framework tree as
  `root = .cumaru` (or the active `CUMARU_ROOT`). The global commands stay
  tree-agnostic (no baked-in `CUMARU_ROOT=` prefix), so installing a second
  project with a custom root never breaks the first. With `--kimi`, `cumaru
  hooks session`, `cumaru hooks prompt`, and `cumaru hooks pretool` do nothing
  unless that marker exists in the working directory; they resolve the tree
  from `CUMARU_ROOT` if set, then the marker's `root =` line. In a marked
  project the session and prompt hooks wrap the payload in Kimi's
  `hookSpecificOutput.additionalContext` JSON field (Kimi ignores plain stdout
  for context injection), and `pretool` returns the `permissionDecision: "deny"`
  JSON contract Kimi expects.
- **Shared ownership:** all marked projects on the machine share the same three
  global hook rules. `cumaru update agent kimi --clear` and `cumaru uninstall`
  remove only the project's marker, `.kimi-code/AGENTS.md` block, and skills;
  they **never remove the shared global `[[hooks]]`**, which become silent
  no-ops once no marker is present. To retire the global rules completely,
  delete the three Cumaru `[[hooks]]` tables from `config.toml` manually.
  Clear/uninstall never touches a root `AGENTS.md` on the Kimi side; when a
  root `AGENTS.md` exists and was not otherwise modified in the same run, the
  CLI prints a note on stderr confirming it was left untouched.
- **Reload:** with Kimi's default file watching, edits to `config.toml` apply to
  running sessions automatically; otherwise run `/reload`.

## Install and switch

```bash
cumaru install
cumaru install agent claude
cumaru install agent codex
cumaru install agent opencode
cumaru install agent kimi             # also merges user-wide ~/.kimi-code/config.toml hooks

cumaru update agent opencode --apply         # refresh the complete OpenCode set
cumaru update agent codex --with git --apply  # refresh Codex and add the Git opt-in
cumaru update agent claude --clear    # immediately clear Claude-owned files
cumaru update agent --clear           # immediately clear every adapter set
```

Project install writes after preflight and has no preview. `update agent
<agent>` previews the complete managed adapter refresh unless `--apply` is
present. Repeat `--with <skill>` to add opt-ins; unselected opt-ins remain
untouched. Offline `agent [<agent>] --clear` is
the exception: it mutates immediately after the Git recovery check and does not
require `--apply`. In a Git work tree, pending changes block the operation;
outside Git, Cumaru warns and continues without a recovery point. With an agent
it removes only that adapter's marked
instruction block, `cumaru-*` skills, namespaced commands, and exact OpenCode
instruction entries. Without an agent it performs the same owned-artifact
cleanup across every supported adapter. Adopter-owned files and adapter
directories remain.

## OpenCode V2

Cumaru installs native skills in `.opencode/skills/` and command launchers in
`.opencode/commands/cumaru/`. Use `/cumaru/<name>` (for example `/cumaru/doctor`),
not the Generic `/cumaru:<name>` spelling.

**Project config.** Cumaru checks `.opencode/opencode.jsonc`,
`.opencode/opencode.json`, `opencode.jsonc`, and `opencode.json`, in that order.
If exactly one already contains Cumaru instruction entries, Cumaru keeps using
that file even if a higher-priority candidate exists. If more than one contains
owned entries, install and refresh stop before writing and name the conflicting
files. Otherwise Cumaru uses the first existing file or creates
`.opencode/opencode.json` if none exists. This is Cumaru's edit order, not
OpenCode's full config discovery order. Cumaru does not edit parent, global,
or system config.

Cumaru maintains one ordered sequence in `instructions`: `.cumaru/index.md`,
`.cumaru/domain.md`, and `.opencode/cumaru-context.md`. Refresh replaces the
legacy `.cumaru/disciplines/*.md` entry and consolidates duplicate or reordered
Cumaru entries. Unrelated settings, instruction entries, and JSONC comments
are preserved without reformatting the whole file. Clear and uninstall strip
exact Cumaru entries from all four project config paths and keep the config
files, even if no other instructions remain.

**Context.** The adapter installs `.opencode/plugins/cumaru-context/index.js`
for OpenCode's native auto-discovery, without adding a `plugins` entry. When
OpenCode loads the plugin, its V2 `context` hook runs `cumaru hooks session`
and `cumaru hooks prompt` in parallel from the project root with its installed
tree selected. It adds their nonempty output to system context in that order
on each conversation request, including continuations after a tool call,
without modifying stored messages. It does not run for auxiliary requests
such as title generation. If either payload is absent,
`.opencode/cumaru-context.md` directs the agent to run `cumaru hooks session`
or `cumaru hooks prompt` from the project root, with `CUMARU_ROOT=<name>`
prefixed for a renamed tree. Doctor checks the installed config, fallback,
and plugin files, not runtime delivery.

**Installed knowledge.** Use the Cumaru CLI to discover and read the installed
knowledge tree (`.cumaru/` or the configured installation name), even when you
know the file path. Use [`cumaru context`](context.md) or [`cumaru tree`](tree.md)
for discovery, [`cumaru map`](map.md) to outline a file, and [`cumaru get`](get.md)
to read it. Use tree-relative selectors; run from the project root with the
installed `CUMARU_ROOT` for a renamed tree. If the CLI cannot retrieve the
content, report the gap without falling back to direct reads or raw searches
in the tree. The rule does not replace adapter-managed bootstrap. Use ordinary
tools for project files outside the tree, even if opted into the
[`meta.context.source` index](context.md#scopes).

**Targeted read and search guard.** The V2 [permission hook](https://opencode.ai/docs/build/plugins/server#permissions-1)
denies these tool calls before they return content:

- Native `read` with a path in `resources` at or under the installed tree.
- Native `grep` or `glob` with `metadata.path` at or under the installed tree.
- A simple shell `rg` command with a positional pattern and a literal path
  operand explicitly targeting the tree. Relative operands are interpreted
  from the project root because the permission event does not provide the
  shell's working directory.
- The existing `cumaru hooks pretool` matches for shell reads of Markdown in
  the tree (`cat`, `head`, `tail`, and non-in-place `sed`).

The native path and `rg` checks use lexical containment, not filesystem alias
resolution. The guard returns CLI guidance as the denial reason. Explicit
configured denies remain final; non-matches and unsuccessful `pretool` calls
leave the existing decision unchanged. The guard does not cover broad searches
that do not explicitly target the tree or arbitrary shell forms. It is not a
filesystem sandbox. Real-model adherence to the CLI-only guidance remains
unverified.

**Shared skills.** OpenCode can also discover `.agents/skills/`, which Generic
and Codex share. OpenCode refresh warns about existing shared
Cumaru skills and leaves them untouched. Before deleting shared copies, confirm
that no other adapter needs them and obtain explicit user approval. Scoped
`cumaru update agent opencode --clear` removes the native Cumaru plugin,
fallback, skills, commands, and config entries, leaving `.agents/skills/`
untouched. All-adapter clear and uninstall have a broader scope.

### Refresh and verify an existing OpenCode project

Updating or rebuilding the binary does not install the project plugin or replace
installed skills. From the adopter root, run `cumaru update agent opencode --prose`
to preview the integration and framework Markdown refresh together. Review the
plan, then rerun it with `--apply` on a clean committed baseline if the project
uses Git. Omit `--prose` to refresh only the integration.

OpenCode must resolve `cumaru` on the server process's `PATH`; the version in
your terminal alone does not prove that. After refresh, open a new session and
test `/cumaru/role <role>` with a declared role. Use `/reload` if OpenCode has
not picked up the project changes. Check the tool trace for CLI discovery and
retrieval, not just the final answer. If an old recipe still runs, check which
skill copy OpenCode loaded before changing anything under `.agents/skills/`.

Role loading, automatic discipline delivery, denial before content is returned,
and a model's choice to use the CLI without being prompted are separate checks.
See the [runtime verification](../durable-memory/specs/agent-adapters.md#verification)
for the scripted checks and their limits.

## Upstream contracts

- [Codex custom instructions with AGENTS.md](https://developers.openai.com/codex/guides/agents-md)
- [Codex repository skills](https://developers.openai.com/codex/skills)
- [Claude Code skills and compatible commands](https://code.claude.com/docs/en/skills)
- [Claude Code project configuration](https://code.claude.com/docs/en/claude-directory)
- [OpenCode V2 configuration](https://opencode.ai/docs/config)
- [OpenCode V2 instructions](https://opencode.ai/docs/instructions)
- [OpenCode V2 plugins](https://opencode.ai/docs/build/plugins)
- [OpenCode commands](https://opencode.ai/docs/commands/)
- [OpenCode agent skills](https://opencode.ai/docs/skills/)
- [Kimi Code CLI agent skills](https://www.kimi.com/code/docs/en/kimi-code-cli/customization/skills.html)
- [Kimi Code CLI hooks](https://www.kimi.com/code/docs/en/kimi-code-cli/customization/hooks.html)
- [Kimi Code CLI configuration files](https://www.kimi.com/code/docs/en/kimi-code-cli/configuration/config-files.html)

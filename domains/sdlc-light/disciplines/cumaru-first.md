---
human_revised: false
name: cumaru-first
applies-when: repository work needs any project knowledge base, including Cumaru knowledge navigation, relevance ranking, optional models, domain workflows, semantic tags, reference coverage, health checks, lifecycle close, install, update, migration, or guarded operations under .cumaru/
strictness: 10/10
summary: "Search and read the installed Cumaru tree only through the CLI, even for known paths: context or tree to discover, map to outline, get to read. Use normal tools outside the tree. Mutate only through the right command and never as a side effect."
---

# Use the Cumaru CLI for installed knowledge

**Gate:** before repository work that needs project knowledge, determine whether Cumaru is the relevant
knowledge base or has a relevant surface. When it does, use that command, skill, role, or domain workflow
as the framework entry point. When it does not, use the repository's normal tools without invoking Cumaru
gratuitously.

Strictness 10/10 means this decision gate is mandatory when `applies-when` matches. It does not make
Cumaru mandatory for unrelated work, and loading it grants no new mutation authority.

## Discover knowledge

After the eager bootstrap, when the task needs Cumaru knowledge and its owning file is unknown,
load the installed `cumaru-search` skill (`cumaru-search/SKILL.md` in the agent's skill directory)
and follow its discovery workflow. It owns search routing, candidate selection, and verification.
Search and read the installed tree (`.cumaru/` by default, or `CUMARU_ROOT`)
only through the Cumaru CLI, even when you know the path. Use `cumaru map`
for sections and `cumaru get` for content. If the CLI cannot retrieve the
needed material, report the gap without falling back to direct tools.
Adapter-managed bootstrap and skills in the native skill directory are not
agent reads of the tree.

## Surface map

| Need | Surface |
|---|---|
| Rank knowledge by query relevance or find an exact term | `cumaru context <query-or-term>` (read-only); the `cumaru-search` skill wraps it when the owning file is unknown. |
| Browse a directory and its file summaries | `cumaru tree [<dir>] [--deep]` (read-only). |
| Outline a file or directory by its headings | `cumaru map [<dir-or-md>]` (read-only), then `cumaru get <path:start,end>...` for only the needed sections. |
| Create, copy, move, or remove `.cumaru/` paths | `cumaru fs`; use an editor for ordinary prose. |
| Read, replace, or audit a semantic tag body | `cumaru tag`; tag bodies are opaque adopter data. |
| Measure or reconcile source-reference coverage | `cumaru coverage` (read-only), then the `cumaru-refs` skill. |
| Validate an installed tree or adapter | `cumaru doctor` (read-only) and its remediation skill when needed. |
| Plan, execute, or close domain lifecycle work | The matching domain role and absorb workflow. |
| Apply a named installed discipline to one file | The `cumaru-discipline` skill with the discipline name and project-relative file path. |
| Adopt Cumaru in a project | `cumaru help domains`, then `cumaru install [agent <name>] [--domain <name>]`, which writes after preflight; then `cumaru bootstrap` prints steps for the agent. |
| Refresh framework-owned project artifacts | `cumaru update`: preview by default, `--apply` writes, `--clear` removes immediately after the conditional Git recovery check. `update config` is read-only. |
| Cross a config-version boundary | `cumaru migrate`, which prints read-only instructions for LLM execution. |
| Check CLI identity and config drift | `cumaru version`. |
| Remove a project installation | `cumaru uninstall`; it deletes adopter knowledge and needs confirmation or `--yes`. |
| Replace the global CLI | `cumaru upgrade`; `--check` only compares release tags. |
| Enable encoder ranking | `cumaru model list`, then `cumaru model pull <catalog-name>`. |
| Restore lightweight ranking | `cumaru model release`; cached model files remain available for the next pull. |
| Report an error, an idea, or feedback about Cumaru itself | The `cumaru-feedback` skill, which sends only through `cumaru feedback`. |
| Learn exact flags | `cumaru help <command>`. |

`model pull` downloads and enables one closed catalog entry in `~/.cumaru/<name>/`, verified by
size and checksum. Only run it when the user asked for a model or approved the download; queries never
download. Project update, model download, and global upgrade are independent operations.

## Red flags

- Treating source outside the installed tree as governed. Normal source tools remain available, even for files explicitly indexed through `meta.context.source`.
- Using native reads, globs, grep, or shell readers and searches to inspect the installed tree.
- Mutating `.cumaru/` structure by hand, or using `cumaru fs` to edit prose or tag bodies.
- Running a Cumaru command only because it exists, without a relevant framework surface.
- Bypassing dry-run, role boundaries, command guardrails, blockers, or required user confirmation.
- Treating `cumaru update ... --clear` as a preview; it is an immediate mutation.
- Treating `coverage`, `doctor`, `migrate`, or `update config` as mutating commands, or inventing migration
  decisions mechanically.
- Reading every `context` row in full, or treating a score as a threshold, calibration, or acceptance.
- Downloading a model, upgrading the CLI, or uninstalling as a side effect of another request.

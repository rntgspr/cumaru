# `cumaru update`

Refresh an installed `.cumaru/` tree from the matching source domain at HEAD of
`main`. It never crosses a config version boundary: use `cumaru migrate` for
that transition.

## Usage

```text
cumaru update [<path>] [--prose|--skip-prose] [--apply]
cumaru update agent <agent> [--prose|--skip-prose] [--with <skill>]... [--apply]
cumaru update config
cumaru update agent [<agent>] --clear
```

`<agent>` is `none`, `claude`, `codex`, `kimi`, or `opencode`. Refresh forms
preview unless `--apply` is present. Clear removes managed adapter artifacts
immediately after the Git recovery check. With an agent it is scoped to that
adapter; without one it clears every supported adapter. Clear cannot combine
with `--apply`, prose selectors, or `--with`. For `kimi`,
apply merges the three Cumaru `[[hooks]]` tables into user-level
`$KIMI_CODE_HOME/config.toml` (default `~/.kimi-code/config.toml`), preserving
unrelated settings and hooks; `--clear` removes only the project's Kimi marker,
instructions, and skills while retaining the shared global hook rules.

## Selectors

`--prose` selects the canonical Markdown refresh. `--skip-prose` selects Markdown refresh
while preserving the complete local body, including outside-tag prose and tag
bodies: only leading frontmatter is replaced, and absent source top-level tag
scaffolds are appended. Existing tags, including duplicates, remain unchanged.
If an absent scaffold contains a nested tag already present locally, planning
fails for explicit reconciliation rather than duplicating or moving local data.
Malformed tags or unclosed leading frontmatter fail before publication.

Without `agent`, refresh is content-only and defaults to canonical prose.
With `agent <agent>`, either prose selector adds Markdown to the complete
adapter refresh and can be combined with `--with`. The prose selectors are
mutually exclusive and cannot combine with `update config` or `--clear`.

```bash
cumaru update --skip-prose
cumaru update agent opencode
cumaru update agent codex --skip-prose --with git --apply
```

## Source

Refresh and config reports resolve HEAD of `main` and pin all reads to that commit;
the preview prints it as `source: main (<sha>)`. There is no `--from`, local
checkout, or snapshot source, and no `--domain` flag: the installed
`config.yaml` selects `domains/<domain>/` (`base` selects `domains/__base/`).
A failed lookup is an error; no version is inferred. Binary release tags play
no part in project update.

## Version gate

Only installed version 9 configurations are supported, and the source and local
config integers must be equal. A different source version fails before any
write with `main config version differs; use cumaru migrate`. The CLI build
version (for example `0.9.1`) is unrelated to this gate. Use `cumaru version` to
see installed, latest, status, and drift fields before updating.

## Ownership and replacement

Only entries explicitly marked `framework: true` in both the source and the
installed configured tree are update targets. Ownership is per entry: it never
inherits from a marked directory, and omitted or `false` entries remain
adopter-owned. Literal path overrides map canonical content to the installed
destination; wildcard matches require equal physical selectors and a matching
source file. If a former canonical path still exists, update reports it for
review and never moves or deletes it.

A framework-owned target missing locally is created verbatim from source,
unless its effective local entry declares `optional: true`. To keep a removed
framework file from returning, declare its literal selector as optional, for
example `kiss.md: {framework: true, optional: true}`; a literal sibling wins
over the wildcard. Existing targets are refreshed regardless of `optional`.

Before replacement, update captures every local `<!-- cumaru:NAME -->` body.
It then restores each body at the first corresponding source tag. If a local tag
has no source marker, update inserts it immediately after frontmatter. Thus
tags remain adopter-owned while all content outside tags, including
frontmatter, returns to the canonical source.

Source, local, and candidate documents must all have balanced tags. Missing
closers and crossing tags stop the update without writing. Balanced nested tags
are preserved as part of their top-level body. Duplicate top-level tags are
folded into the first occurrence. When a tag exists only in the source, its
canonical scaffold body is retained.

Adopter prose must live inside a tag body to survive update. Local-only files,
unowned entries, `config.yaml`, bootstrap/migration documents, and adapter
files are untouched by content update. Passing a `<path>` that selects no
framework-owned entry is an error. A remaining `.cumaru/archive/` is reported
for review and left unchanged.

Preview, displayed diffs, and apply use the same expected-content builder.

## Configuration reconciliation

`cumaru update config` is a read-only reconciliation report. It prints removed
JSON Pointers for properties the global model does not allow, the current
`config.yaml`, and a complete candidate (JSON, which is valid YAML). The
candidate fills missing source defaults and retains valid local scalar, array,
and glob choices; a permitted but invalid value is a blocker. The agent decides
which adopter-owned choices to keep and edits `config.yaml` deliberately.

`config.yaml` is never rewritten by Cumaru; `update config --apply` is a usage
error. No persistent backup is created.

## Agent artifacts

`agent <agent>` refreshes the complete managed adapter set: domain skills,
supported command launchers, instructions, and any applicable hooks, plugin,
and fallback. Unrelated native entries are preserved. Generic (`none`) and
OpenCode receive launchers; Claude, Codex, and Kimi invoke skills directly.

From CLI 0.19.1, `update skills`, `update commands`, and `update agent <agent>
--skills` are no longer accepted. Update scripts to use `update agent <agent>`
for the complete integration, with `--with <skill>` for selected opt-ins or a
prose selector to include Markdown.

Add or refresh selected opt-ins alongside the adapter refresh:

```bash
cumaru update agent codex --with git --with pytest
cumaru update agent codex --with git --with pytest --apply
```

`--with` is repeatable and requires a named adapter refresh. Update validates
all requested top-level skills against the pinned source before mutation and
leaves unselected opt-ins untouched. `--clear` needs a valid local config but no network;
it removes exact owned entries and leaves adopter skills and opt-ins in place.
A hooks JSON file that the clear leaves as an empty object is deleted.
[OpenCode V2](agent-adapters.md#opencode-v2) keeps its project configs and a
scoped OpenCode clear leaves `.agents/skills/` intact. OpenCode refresh warns
about shared Cumaru skills instead of removing them.

## Transaction

Complete download, merge planning, and destination checks precede any write.
Every mutating `--apply` or `--clear` then checks whether the project belongs to
a Git work tree. When it does, `git status --porcelain --untracked-files=all`
must be empty, the repository must have a commit, and `.cumaru/config.yaml` plus
`.cumaru/index.md` must be tracked, so Git history remains the recovery point.
Outside Git, Cumaru prints a warning and continues without a recovery point; it
never initializes a repository.

Files are written and removed directly. Cumaru creates no lock, staging
directory, backup, or rollback; detected concurrent edits block the affected
write. Every changed apply or clear runs the doctor checks in quiet mode
afterwards. Clear skips the configuration drift check to stay offline.
A blocking check returns `1` with the published changes left for review;
restore from Git history if needed.

## Recommended flow

1. Run `cumaru version` and report the CLI and config identities separately.
2. Preview content with `cumaru update`.
3. Preview `cumaru update agent <agent>` for each target adapter, even if
   the content preview shows zero changes. Add `--with` to select opt-ins or
   a prose selector to combine Markdown and adapter refresh in one plan.
4. Review each preview and apply the commands with pending changes using
   `--apply`. In a Git work tree, each mutation requires a clean committed
   baseline.
5. Optionally run `cumaru doctor`, then `cumaru tree <directory>` to navigate
   any affected directory.

To refresh an older installed copy of the `cumaru-update` skill, run
`cumaru update agent <agent> --apply` from the project root.

## Exit codes

- `0` — success.
- `1` — validation, network, version gate, runtime, write, or post-check failure.
- `2` — usage error.

## Related

- [`cumaru migrate`](migrate.md) — prints the current migration instructions.
- [`cumaru tree`](tree.md) — filesystem-backed navigation.
- [`cumaru doctor`](doctor.md) — validates the resulting tree.

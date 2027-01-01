---
human_revised: false
version: 3
name: cumaru-search
description: Discover and verify relevant knowledge in the installed Cumaru tree when a task needs project evidence. Use the Cumaru CLI for concepts, exact terms, tree navigation, and known paths, without direct reads or raw search in the tree. Source-code search can use normal tools.
summary: Discover Cumaru knowledge through context or tree, follow declared relations, and verify selected evidence through map and get without direct file access.
---

# Discover Cumaru knowledge

After bootstrap, use the installed tree (`.cumaru/` by default, or
`CUMARU_ROOT`). Search and read it only through the Cumaru CLI, even when the
path is known. Use the installed domain's pillars and semantic links rather
than assuming a `specs/` directory.

## Choose the discovery route

> **Never pass `--cli` to `cumaru context`.** That flag is for humans; agents
> call `cumaru context "<query>"` and read only the result rows. A nonzero exit
> with no rows means the search failed; fall back to `cumaru tree`.

| Task signal | First action |
|---|---|
| Conceptual question or unclear location | Run `cumaru context "<concise English query>"`. Translate the intent when needed. |
| Exact identifier or literal phrase | Run `cumaru context "<term>"` with the term kept intact; it ranks the hosts that mention it. |
| Known area, or a need to inspect the knowledge structure | Run `cumaru tree <area>` and select candidates by summary; recurse only into relevant directories. |
| Known file | Run `cumaru get <path>` if small, or `cumaru map <path>` and then `cumaru get <selector>` for selected sections. Skip discovery. |

Paths passed to `tree`, `map`, and `get` are relative to the installed tree
(`cumaru tree specs/auth`, not `.cumaru/specs/auth`).

## Select and verify

1. Inspect the returned paths and signals. For `context`, start with the most
   promising ranked candidates. A Markdown row is a `cumaru get` selector
   relative to `.cumaru/`; pass it to `get` unchanged. A source row starts with
   `./` and is relative to the project root; `get` rejects it, so read its
   `START,END` lines with normal tools, for example `sed -n 'START,ENDp' PATH`.
   Scores are experimental and backend-specific; no score threshold proves
   relevance or absence of knowledge.
2. When a selected host is large or its range spans the whole file, run
   `cumaru map <path>` and read only the relevant section with
   `cumaru get <path:start,end>`.
3. Expand relations before answering. Read the selected host's `depends-on`,
   `relates`, and domain-declared link fields, and run `cumaru tree` on its
   directory to see sibling summaries. Load only related files that matter to
   the task, and keep any active plan's context boundaries.
4. If the contents do not answer the question, refine the query or switch to
   bounded tree discovery and inspect promising sections with `map` and `get`.
   A weak ranking is not proof that no relevant file exists. If the CLI cannot
   retrieve the evidence, report the gap; do not fall back to direct reads or
   raw search in the installed tree.
5. Stop when the evidence answers the task or further candidates add no relevant
   information. Report the supporting paths, the relations you followed, and
   remaining gaps; do not load the entire tree or every ranked body.

Report command errors and partial results explicitly. A present invalid encoder
is an error, not permission to remove it or silently change the backend. Model
downloads require their own user authorization; search never installs models.
Use `cumaru help <command>` for CLI details. Source-code inspection and subsequent
edits remain with the task's normal tools and domain workflow.

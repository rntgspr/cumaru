---
human_revised: false
version: 2
name: cumaru-search
description: Discover relevant knowledge in a project's .cumaru/ when the task needs it and the owning file is unknown. Every discovery route, including exact terms, starts at a Cumaru surface so that summaries and declared relations stay in view, with raw text search as the second option; then read selected evidence. Known file paths can be read directly; source-code search stays with normal repository tools.
summary: Discover Cumaru knowledge through Cumaru surfaces first (context for concepts and exact terms, tree for structure, map and get for sections), follow declared relations, then verify selected file contents.
---

# Discover Cumaru knowledge

Use the current project's `.cumaru/` after its normal bootstrap. This workflow
is read-only and applies across domains; use the installed domain's pillars
and semantic links rather than assuming a `specs/` directory.

Start every search at a Cumaru surface. A raw text search over `.cumaru/` is
the second option: it returns matching lines without summaries, pillar
structure, or declared links (`depends-on`, `relates`, and domain fields), so
used first it loses the relations that decide which other files matter.

## Choose the discovery route

> **Never pass `--cli` to `cumaru context`.** That flag is for humans; agents
> call `cumaru context "<query>"` and read only the result rows. A nonzero exit
> with no rows means the search failed; fall back to `cumaru tree`.

| Task signal | First action |
|---|---|
| Conceptual question or unclear location | Run `cumaru context "<concise English query>"`. Translate the intent when needed. |
| Exact identifier or literal phrase | Run `cumaru context "<term>"` with the term kept intact; it ranks the hosts that mention it. |
| Known area, or a need to inspect the knowledge structure | Run `cumaru tree <area>` and select candidates by summary; recurse only into relevant directories. |
| Known file | Read it directly, or run `cumaru map <path>` first when it is large; discovery is unnecessary. |

Paths passed to `tree`, `map`, and `get` are relative to `.cumaru/`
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
   bounded tree discovery. As a second option after a Cumaru surface, run
   `rg -n -F -- "<term>" .cumaru` to find or confirm every occurrence of an exact
   term, then return to step 3 for each new matching host. A weak ranking
   is not proof that no relevant file exists.
5. Stop when the evidence answers the task or further candidates add no relevant
   information. Report the supporting paths, the relations you followed, and
   remaining gaps; do not load the entire tree or every ranked body.

Report command errors and partial results explicitly. A present invalid encoder
is an error, not permission to remove it or silently change the backend. Model
downloads require their own user authorization; search never installs models.
Use `cumaru help <command>` for CLI details. Source-code inspection and subsequent
edits remain with the task's normal tools and domain workflow.

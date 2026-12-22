---
human_revised: false
targets: [meta]
summary: Framework guidance for Vault Memory domain and its required workflow.
---

<!-- cumaru:components -->
| Link | Description |
|------|-------------|
_(replace with memory domains, vault folders, or important external collections)_
<!-- /cumaru:components -->

<!-- cumaru:root -->
_(empty - replace with adopter-specific context for this vault)_
<!-- /cumaru:root -->

<!-- cumaru:authority -->
Source authority, highest first. A node's `authority:` names one rank.

1. `policy`
2. `handbook`
3. `wiki`
4. `notes`
<!-- /cumaru:authority -->

# Vault Memory domain

This domain turns loose captured material, rough drafts, and durable memory
nodes into a typed graph. It is designed for personal or team vaults where raw
inputs are processed by an LLM and only distilled, useful knowledge survives as
permanent memory.

## Pillars

```
.cumaru/
├── index.md       <- kernel (identical across domains)
├── config.yaml    <- canonical contract
├── domain.md      <- this file
├── inbox/         <- raw captured material; transient by default
├── drafts/        <- working notes and guided rough thinking
├── memories/      <- durable graph-shaped memory nodes
├── attachments/   <- retained source files that should outlive inbox cleanup
├── roles/         <- agent roles
└── templates/     <- entity templates
```

- **`inbox/`** holds raw captures: pasted text, URLs, PDFs, images, audio notes,
  or any other input. A capture is processed into a draft, a memory, an
  attachment, or rejected; processed captures are removed by default.
- **`drafts/`** holds rough thinking that may or may not become memory. Drafts
  are durable enough to revisit, but they are not agent memory yet.
- **`memories/`** holds canonical memory nodes. Each node has a concise
  statement, optional notes, typed frontmatter relationships, and a `relations`
  table for graph traversal.
- **`attachments/`** holds retained evidence files. Use it only when a source
  file needs to outlive the transient inbox.

## Flow

```
inbox/ -> drafts/ -> memories/
   |         |          ^
   |         +----------+
   +-> attachments/ when source files must be retained
```

The default lifecycle is capture, distill, link, then clean up. The durable
memory should be self-contained. Raw inbox material is not archival storage.

## Memory Graph

Graph edges live in frontmatter so they are machine-readable:

- `relates` - broad connection.
- `supports` - strengthens or evidences another node.
- `contradicts` - conflicts with another node.
- `supersedes` / `superseded-by` - replacement relationship.
- `part-of` - hierarchy or containment.
- `similar-to` - near duplicate or adjacent concept.
- `derived-from` - capture, draft, URL, or retained attachment used to create
  the memory.

The optional `<!-- cumaru:relations -->` table mirrors the most important graph
edges for humans and LLM traversal.

## Disambiguation

Several sources describing one organization must converge on one node per fact.

- **Search before write.** `cumaru-distill` searches existing nodes and their
  aliases before creating one.
- **Terms.** `aliases:` lists every other name for a node; one alias belongs to
  one node only. A `type: term` node (`templates/term.md`) defines a concept,
  its synonyms, and the words that are not synonyms.
- **Status.** `status:` is `canonical`, `disputed`, or `superseded`. A
  `contradicts` edge makes both nodes `disputed` until one is chosen; the other
  becomes `superseded` with `superseded-by`.
- **Authority.** `authority:` names a rank from the `authority` tag above. The
  higher rank wins a conflict; equal or unknown ranks go to the user. Edit the
  tag to set this vault's own order.
- **Validity.** `valid-from:` / `valid-until:` state when a fact holds, unlike
  `last_update`, which dates the edit. Superseded facts keep their dates and
  stay in the graph.

`cumaru doctor` checks these rules deterministically from the `memories`
field rules in `config.yaml` and only reports: an alias claimed by two nodes or
a `superseded` node without `superseded-by` is an error; a `disputed` node and a
`contradicts`, `similar-to`, or `supersedes` / `superseded-by` edge present on
one side only are warnings. It never edits a node or resolves a conflict.

## Roles

- **Keeper** - maintains the vault memory graph. Reads and writes every pillar,
  distills captures and drafts, links memories, and prunes processed inbox
  entries with user confirmation.

### Shallow indexes per role

| Role | Shallow indexes loaded |
|---|---|
| Keeper | `inbox/index.md`, `drafts/index.md`, `memories/index.md`, `attachments/index.md` |

## Execution disciplines

Framework-shipped conduct for *how* work is done — distinct from the pillars, which hold *what* the
vault knows. Every modular file in `disciplines/` is loaded at context start; `applies-when:` controls
when its rules apply, never whether its body is loaded. `disciplines/index.md` defines how
`strictness:` controls required consideration.

| Discipline | Applies when | File |
|---|---|---|
| cumaru-first | repository work can benefit from a relevant Cumaru surface | `disciplines/cumaru-first.md` |
| introspect | closing a task or a substantive addition authored in code or prose | `disciplines/introspect.md` |

## Domain Context

This domain is not an Obsidian clone and does not try to index everything by
default. Tags, paths, frontmatter, and relation tables are the first retrieval
layer. Embeddings or web search may rank candidates after structural filtering,
but permanent memory remains explicit, typed, and reviewable.

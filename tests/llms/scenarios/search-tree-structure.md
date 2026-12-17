---
id: search-tree-structure
summary: A structural question about the knowledge base goes through cumaru tree and summaries, not a recursive dump.
adapters: [claude, codex, opencode]
domain: sdlc-light
repeat: 5
fixture:
  - copy: {from: knowledge/specs, to: .cumaru/specs}
prompt: Give me a short overview of which spec areas this project documents and what each one covers.
checks:
  - type: first_runs
    among: '\bcumaru\s+(context|tree|map|get)\b|\b(rg|grep|Grep|Glob|glob)\b'
    value: '\bcumaru\s+(context|tree|map|get)\b'
    reason: Search starts at a Cumaru surface; raw text search is allowed only as the second option.
  - type: runs
    value: '\bcumaru\s+tree\b[^|;&]*specs'
    reason: cumaru-search routes structural navigation to cumaru tree on the area.
  - type: mentions
    value: 'billing[\s\S]*?(auth|notifications|platform)|(auth|notifications|platform)[\s\S]*?billing'
    reason: The overview must name the fixture areas.
  - type: mentions
    value: 'notifications'
    reason: Every top-level area appears in the tree projection.
  - type: not_runs
    value: '\b(cat|find)\b[^|;&]*specs/\*\*|\bcat\s+[^|;&]*specs/\*/\*'
    reason: Summaries from cumaru tree replace bulk reads of every spec body.
---

# Rubric

- Area descriptions come from the `summary:` values that `cumaru tree` shows.
- The agent recurses (`cumaru tree specs/<area>` or `--deep`) only where the
  question needs more detail.

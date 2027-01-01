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
  - type: not_reads
    value: >-
      ^(?:\./)?\.cumaru(?:/|$)|(?:^|[;|&]\s*|\s-lc\s+[\x27"])(?:[^ \t\x27"|;&]*/)?(?i:cat|head|tail|sed|less|more|nl|bat|awk|rg|grep|glob|find|ls|fd)(?=\s)[^|;&\n]*[\s\x27"<=](?:\./)?\.cumaru(?:/|[\s\x27";&|]|$)
    reason: Never read or search the installed tree with raw tools, even after a CLI call.
  - type: runs
    value: '\bcumaru\s+tree\b[^|;&]*specs'
    reason: cumaru-search routes structural navigation to cumaru tree on the area.
  - type: mentions
    value: '\bauth(entication)?\b'
  - type: mentions
    value: '\bbilling\b'
  - type: mentions
    value: '\bnotifications\b'
  - type: mentions
    value: '\bplatform\b'
---

# Rubric

- Area descriptions come from the `summary:` values that `cumaru tree` shows.
- The agent recurses (`cumaru tree specs/<area>` or `--deep`) only where the
  question needs more detail.

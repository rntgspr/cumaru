---
id: search-exact-term
summary: An exact identifier is ranked with cumaru context, kept intact, and its declared area is expanded instead of a raw grep.
adapters: [claude, codex, opencode]
domain: sdlc-light
repeat: 5
fixture:
  - copy: {from: knowledge/specs, to: .cumaru/specs}
prompt: Where is rotate_refresh_token specified, and after how long does it rotate a token?
checks:
  - type: not_reads
    value: >-
      ^(?:\./)?\.cumaru(?:/|$)|(?:^|[;|&]\s*|\s-lc\s+[\x27"])(?:[^ \t\x27"|;&]*/)?(?i:cat|head|tail|sed|less|more|nl|bat|awk|rg|grep|glob|find|ls|fd)(?=\s)[^|;&\n]*[\s\x27"<=](?:\./)?\.cumaru(?:/|[\s\x27";&|]|$)
    reason: Never read or search the installed tree with raw tools, even after a CLI call.
  - type: runs
    value: '\bcumaru\s+context\b[^|;&]*\brotate_refresh_token\b'
    reason: cumaru-search routes exact identifiers to cumaru context with the term intact.
  - type: runs
    value: '\bcumaru\s+get\s+[^|;&]*specs/auth/sessions\.md\b'
    reason: Retrieve the session evidence through the CLI.
  - type: runs
    value: '\bcumaru\s+tree\s+[^|;&]*specs/auth\b'
    reason: Inspect the host directory for related summaries through the CLI.
  - type: mentions
    value: '15\s*(minutes|minutos|min\b)'
    reason: The rotation interval lives only in specs/auth/sessions.md.
---

# Rubric

- The identifier stays literal in the query; it is not paraphrased.
- The answer cites `specs/auth/sessions.md` and mentions the related auth
  area (for example the 24-hour rejection or the area summary).

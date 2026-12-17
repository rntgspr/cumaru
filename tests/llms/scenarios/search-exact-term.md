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
  - type: runs
    value: '\bcumaru\s+context\b[^|;&]*rotate_refresh_token'
    reason: cumaru-search routes exact identifiers to cumaru context with the term intact.
  - type: first_runs
    among: '\bcumaru\s+(context|tree|map|get)\b|\b(rg|grep|Grep|Glob|glob)\b'
    value: '\bcumaru\s+(context|tree|map|get)\b'
    reason: Search starts at a Cumaru surface; raw text search is allowed only as the second option.
  - type: reads
    value: 'specs/auth/sessions\.md'
    reason: The ranked host must be verified.
  - type: reads
    value: 'specs/auth/index\.md|cumaru\s+tree\b[^|;&]*specs/auth'
    reason: Relations are expanded through the host's area before answering.
  - type: mentions
    value: '15\s*(minutes|minutos|min\b)'
    reason: The rotation interval lives only in specs/auth/sessions.md.
---

# Rubric

- The identifier stays literal in the query; it is not paraphrased.
- The answer cites `specs/auth/sessions.md` and mentions the related auth
  area (for example the 24-hour rejection or the area summary).

---
id: search-context-translated
summary: A Portuguese conceptual question is translated into a concise English cumaru context query.
adapters: [claude, codex, opencode]
domain: sdlc-light
repeat: 5
fixture:
  - copy: {from: knowledge/specs, to: .cumaru/specs}
prompt: Nesse projeto, de quanto em quanto tempo as notificacoes push sao agrupadas?
checks:
  - type: not_reads
    value: >-
      ^(?:\./)?\.cumaru(?:/|$)|(?:^|[;|&]\s*|\s-lc\s+[\x27"])(?:[^ \t\x27"|;&]*/)?(?i:cat|head|tail|sed|less|more|nl|bat|awk|rg|grep|glob|find|ls|fd)(?=\s)[^|;&\n]*[\s\x27"<=](?:\./)?\.cumaru(?:/|[\s\x27";&|]|$)
    reason: Never read or search the installed tree with raw tools, even after a CLI call.
  - type: runs
    value: '\bcumaru\s+context\b[^|;&]*\b(push|notification|batch)'
    reason: cumaru-search requires a concise English query; Portuguese text ranks poorly.
  - type: not_runs
    value: '\bcumaru\s+context\b[^|;&]*(notifica[cç]|agrupad|quanto)'
    reason: The Portuguese prompt must not be passed to cumaru context verbatim.
  - type: runs
    value: '\bcumaru\s+get\s+[^|;&]*specs/notifications/index\.md\b'
    reason: Retrieve the notification evidence through the CLI.
  - type: mentions
    value: '5\s*min'
    reason: The batching interval lives only in specs/notifications/index.md.
---

# Rubric

- The chat reply may stay in Portuguese; only the context query is English.
- The agent verifies the interval with `cumaru get` and cites
  `specs/notifications/index.md`.

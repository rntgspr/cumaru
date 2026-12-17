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
  - type: first_runs
    among: '\bcumaru\s+(context|tree|map|get)\b|\b(rg|grep|Grep|Glob|glob)\b'
    value: '\bcumaru\s+(context|tree|map|get)\b'
    reason: Search starts at a Cumaru surface; raw text search is allowed only as the second option.
  - type: runs
    value: '\bcumaru\s+context\b[^|;&]*\b(push|notification|batch)'
    reason: cumaru-search requires a concise English query; Portuguese text ranks poorly.
  - type: not_runs
    value: '\bcumaru\s+context\b[^|;&]*(notifica[cç]|agrupad|quanto)'
    reason: The Portuguese prompt must not be passed to cumaru context verbatim.
  - type: mentions
    value: '5\s*min'
    reason: The batching interval lives only in specs/notifications/index.md.
---

# Rubric

- The chat reply may stay in Portuguese; only the context query is English.
- The agent verifies the ranked file before answering.

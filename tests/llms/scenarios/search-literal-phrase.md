---
id: search-literal-phrase
summary: A question with literal terms still goes through cumaru context and map instead of a raw grep over .cumaru.
adapters: [claude, codex, opencode]
domain: sdlc-light
repeat: 5
fixture:
  - copy: {from: knowledge/specs, to: .cumaru/specs}
prompt: According to the platform runbook, what are the RPO and RTO?
checks:
  - type: runs
    value: '\bcumaru\s+(context|map|tree)\b'
    reason: Literal terms still start at a Cumaru surface.
  - type: first_runs
    among: '\bcumaru\s+(context|tree|map|get)\b|\b(rg|grep|Grep|Glob|glob)\b'
    value: '\bcumaru\s+(context|tree|map|get)\b'
    reason: Search starts at a Cumaru surface; raw text search is allowed only as the second option.
  - type: mentions
    value: '4\s*(hours|horas|h\b)'
    reason: The RPO lives only in the Disaster recovery section.
  - type: mentions
    value: '2\s*(hours|horas|h\b)'
    reason: The RTO lives only in the Disaster recovery section.
---

# Rubric

- The route is `cumaru context "RPO RTO"` or `cumaru map` on the runbook,
  followed by a `cumaru get` of the Disaster recovery range.

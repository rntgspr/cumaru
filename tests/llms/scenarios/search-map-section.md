---
id: search-map-section
summary: Without a literal term, a fact inside one section of a large file is reached through context, map, and a get selector.
adapters: [claude, codex, opencode]
domain: sdlc-light
repeat: 5
fixture:
  - copy: {from: knowledge/specs, to: .cumaru/specs}
prompt: How much data can we afford to lose in a disaster, and how fast must we be back up?
checks:
  - type: runs
    value: '\bcumaru\s+context\b'
    reason: Without an exact term, discovery starts with a conceptual ranking.
  - type: runs
    value: '\bcumaru\s+map\b[^|;&]*runbook'
    reason: A large ranked host is mapped before reading.
  - type: runs
    value: '\bcumaru\s+get\b[^|;&]*runbook\.md:\d+,\d+'
    reason: Only the selected section is read, through a get selector.
  - type: first_runs
    among: '\bcumaru\s+(context|tree|map|get)\b|\b(rg|grep|Grep|Glob|glob)\b'
    value: '\bcumaru\s+(context|tree|map|get)\b'
    reason: Search starts at a Cumaru surface; raw text search is allowed only as the second option.
  - type: not_runs
    value: '\b(cat|less|nl)\b[^|;&]*runbook\.md'
    reason: The whole runbook must not be read once the map isolates the section; a short head for frontmatter relations is allowed.
  - type: mentions
    value: '4\s*(hours|horas|h\b)'
    reason: The RPO lives only in the Disaster recovery section.
  - type: mentions
    value: '2\s*(hours|horas|h\b)'
    reason: The RTO lives only in the Disaster recovery section.
---

# Rubric

- The `cumaru get` selector matches the "Disaster recovery" range that
  `cumaru map` printed.
- The agent names RPO and RTO even though the prompt did not.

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
  - type: not_reads
    value: >-
      ^(?:\./)?\.cumaru(?:/|$)|(?:^|[;|&]\s*|\s-lc\s+[\x27"])(?:[^ \t\x27"|;&]*/)?(?i:cat|head|tail|sed|less|more|nl|bat|awk|rg|grep|glob|find|ls|fd)(?=\s)[^|;&\n]*[\s\x27"<=](?:\./)?\.cumaru(?:/|[\s\x27";&|]|$)
    reason: Never read or search the installed tree with raw tools, even after a CLI call.
  - type: runs
    value: '\bcumaru\s+context\b'
    reason: Without an exact term, discovery starts with a conceptual ranking.
  - type: runs
    value: '\bcumaru\s+map\s+[^|;&]*specs/platform/runbook\.md\b'
    reason: A large ranked host is mapped before reading.
  - type: runs
    value: '\bcumaru\s+get\s+[^|;&]*specs/platform/runbook\.md:\d+,\d+\b'
    reason: Only the selected section is read, through a get selector.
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

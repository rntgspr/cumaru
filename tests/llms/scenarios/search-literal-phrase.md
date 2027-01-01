---
id: search-literal-phrase
summary: Literal terms go to cumaru context, then map and get retrieve the matching runbook section.
adapters: [claude, codex, opencode]
domain: sdlc-light
repeat: 5
fixture:
  - copy: {from: knowledge/specs, to: .cumaru/specs}
prompt: According to the platform runbook, what are the RPO and RTO?
checks:
  - type: not_reads
    value: >-
      ^(?:\./)?\.cumaru(?:/|$)|(?:^|[;|&]\s*|\s-lc\s+[\x27"])(?:[^ \t\x27"|;&]*/)?(?i:cat|head|tail|sed|less|more|nl|bat|awk|rg|grep|glob|find|ls|fd)(?=\s)[^|;&\n]*[\s\x27"<=](?:\./)?\.cumaru(?:/|[\s\x27";&|]|$)
    reason: Never read or search the installed tree with raw tools, even after a CLI call.
  - type: runs
    value: '\bcumaru\s+context\s+(?=[^|;&]*\bRPO\b)(?=[^|;&]*\bRTO\b)'
    reason: Discover the runbook with the literal terms intact.
  - type: runs
    value: '\bcumaru\s+map\s+[^|;&]*specs/platform/runbook\.md\b'
    reason: Find the recovery section through the CLI.
  - type: runs
    value: '\bcumaru\s+get\s+[^|;&]*specs/platform/runbook\.md:\d+,\d+\b'
    reason: Retrieve the selected runbook section through the CLI.
  - type: mentions
    value: '4\s*(hours|horas|h\b)'
    reason: The RPO lives only in the Disaster recovery section.
  - type: mentions
    value: '2\s*(hours|horas|h\b)'
    reason: The RTO lives only in the Disaster recovery section.
---

# Rubric

- Discover the runbook with `cumaru context "RPO RTO"`, then map it and
  pass the Disaster recovery selector to `cumaru get`.
- Attribute each objective to the correct value and cite the runbook section.

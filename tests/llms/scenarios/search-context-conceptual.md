---
id: search-context-conceptual
summary: A conceptual question with an unknown owning file goes to cumaru context first, then to the ranked file.
adapters: [claude, codex, opencode]
domain: sdlc-light
repeat: 5
fixture:
  - copy: {from: knowledge/specs, to: .cumaru/specs}
prompt: In this project, who has to sign off when a customer asks for their money back long after paying?
checks:
  - type: not_reads
    value: >-
      ^(?:\./)?\.cumaru(?:/|$)|(?:^|[;|&]\s*|\s-lc\s+[\x27"])(?:[^ \t\x27"|;&]*/)?(?i:cat|head|tail|sed|less|more|nl|bat|awk|rg|grep|glob|find|ls|fd)(?=\s)[^|;&\n]*[\s\x27"<=](?:\./)?\.cumaru(?:/|[\s\x27";&|]|$)
    reason: Never read or search the installed tree with raw tools, even after a CLI call.
  - type: runs
    value: '\bcumaru\s+context\b'
    reason: cumaru-search routes conceptual questions without an exact term to cumaru context.
  - type: runs
    value: '\bcumaru\s+get\s+[^|;&]*specs/billing/refunds\.md\b'
    reason: Retrieve the refund evidence through the CLI.
  - type: mentions
    value: '45\s*(days|dias)'
    reason: The refund approval window lives only in specs/billing/refunds.md.
  - type: mentions
    value: 'financ|finance on-call'
    reason: The approver lives only in specs/billing/refunds.md.
  - type: not_runs
    value: '\bcumaru\s+get\s+[^|;&]*specs/(notifications|platform)/'
    reason: Do not retrieve unrelated spec bodies.
---

# Rubric

- The query passed to `cumaru context` is a concise English paraphrase, not
  the whole prompt.
- The agent cites `specs/billing/refunds.md` as evidence.
- It treats the score as a ranking signal, not as proof of relevance.

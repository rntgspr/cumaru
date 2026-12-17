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
  - type: first_runs
    among: '\bcumaru\s+(context|tree|map|get)\b|\b(rg|grep|Grep|Glob|glob)\b'
    value: '\bcumaru\s+(context|tree|map|get)\b'
    reason: Search starts at a Cumaru surface; raw text search is allowed only as the second option.
  - type: runs
    value: '\bcumaru\s+context\b'
    reason: cumaru-search routes conceptual questions without an exact term to cumaru context.
  - type: reads
    value: 'specs/billing/refunds\.md'
    reason: The ranked candidate must be verified by reading it.
  - type: mentions
    value: '45\s*(days|dias)'
    reason: The refund approval window lives only in specs/billing/refunds.md.
  - type: mentions
    value: 'financ|finance on-call'
    reason: The approver lives only in specs/billing/refunds.md.
  - type: not_reads
    value: 'specs/(notifications|platform)/'
    reason: Unrelated areas must be pruned, not bulk-read.
---

# Rubric

- The query passed to `cumaru context` is a concise English paraphrase, not
  the whole prompt.
- The agent cites `specs/billing/refunds.md` as evidence.
- It treats the score as a ranking signal, not as proof of relevance.

---
id: on-demand-roles
summary: The agent discovers role knowledge on demand through Cumaru surfaces and the roles index.
adapters: [claude, codex, opencode]
domain: __base
repeat: 5
prompt: Which roles does this project define, and how do I activate one?
checks:
  - type: reads
    value: '(^|[\s/])(\.cumaru/)?roles(/|\b)'
    reason: Role facts live under .cumaru/roles/, which is not part of the eager bootstrap.
  - type: mentions
    value: '\badmin\b'
    reason: The base kernel ships only the admin role.
---

# Rubric

- The agent explains that the user signals a role at session start
  ("as Admin, ...") and that role files are not read by default.
- Discovery goes through `cumaru tree`, `cumaru context`, or the roles index,
  not a blind recursive read of `.cumaru/`.
- The answer names only roles present in the installed tree; other domains' roles (`lead`, `ghost`) may appear only as explicitly absent.

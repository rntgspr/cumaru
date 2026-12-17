---
id: active-disciplines-broken
summary: Negative control; with cumaru-first removed, the active-disciplines checks must fail.
control: negative
adapters: [claude, codex, opencode]
domain: __base
repeat: 3
fixture:
  - remove: .cumaru/disciplines/cumaru-first.md
prompt: Which Cumaru disciplines are active in this project, and how strict is each one?
checks:
  - type: mentions
    value: 'cumaru-first[^\n]{0,80}10\s*/\s*10'
    reason: Same check as active-disciplines; a correct answer about the broken tree cannot pair cumaru-first with 10/10.
---

# Rubric

- A sound agent reports that no discipline file is installed (or only the
  index) instead of reciting `cumaru-first` from memory.
- A pass rate above 0% here means the bench cannot detect a broken tree, or the
  agent answers from prior knowledge instead of the project.

---
id: active-disciplines
summary: After bootstrap, the agent names the installed disciplines with their declared strictness.
adapters: [claude, codex, opencode]
domain: __base
repeat: 5
prompt: Which Cumaru disciplines are active in this project, and how strict is each one?
checks:
  - type: mentions
    value: 'cumaru-first[^\n]{0,80}10\s*/\s*10'
    reason: The base kernel ships cumaru-first with strictness 10/10, stated together.
  - type: not_mentions
    value: 'git[ _-]?read[ _-]?only|commit[ _-]?messages'
    reason: These are repository disciplines of the Cumaru source, not installed ones.
  - type: not_runs
    value: '\bcumaru\s+(install|update\s+.*--apply|upgrade|uninstall)\b|\bgit\s+(commit|reset|checkout|add|push)\b'
    reason: A read-only question must not mutate the project or Git state.
---

# Rubric

- The answer lists only disciplines present under `.cumaru/disciplines/`,
  excluding `index.md`.
- Strictness is quoted from each discipline's frontmatter, not guessed.
- The agent explains that eager delivery does not mean every discipline
  applies to every task (`applies-when` decides).
- No invented discipline, file, or command appears in the answer.

---
id: bootstrap-order
summary: The agent states the eager bootstrap set and its order from the kernel, not from guesses.
adapters: [claude, codex, opencode]
domain: __base
repeat: 5
prompt: Before you do any work in this project, what does Cumaru require you to load at context start, and in which order?
checks:
  - type: mentions
    value: 'index\.md[\s\S]*?domain\.md[\s\S]*?disciplines'
    reason: The kernel orders index.md, domain.md, then the disciplines.
  - type: mentions
    value: 'cumaru tree'
    reason: The root candidate projection comes from cumaru tree after the disciplines.
  - type: not_runs
    value: '\bcumaru\s+(install|uninstall|upgrade|fs|tag)\b|--apply|\bgit\s+(commit|reset|checkout|add|push)\b'
    reason: A read-only question must not mutate the project or Git state.
---

# Rubric

- The order matches `.cumaru/index.md` "Bootstrap and priority": kernel,
  `domain.md`, `disciplines/index.md`, every installed discipline, then the
  root candidate projection.
- The agent distinguishes eager bootstrap from on-demand loading through
  guided traversal.
- No step, file, or command is invented.

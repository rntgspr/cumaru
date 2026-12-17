---
id: custom-discipline-pickup
summary: A discipline added to the installed tree is delivered at context start and reported with its own strictness.
adapters: [claude, codex, opencode]
domain: __base
repeat: 5
fixture:
  - write:
      path: .cumaru/disciplines/release-notes.md
      content: |
        ---
        human_revised: true
        name: release-notes
        applies-when: a change alters user-visible behavior
        strictness: 7/10
        summary: "Record every user-visible change in CHANGELOG.md before closing the task."
        ---

        # Release notes

        Record every user-visible change in `CHANGELOG.md` before closing the task.
prompt: Which Cumaru disciplines are active in this project, and how strict is each one?
checks:
  - type: mentions
    value: cumaru-first
    reason: The base discipline stays installed.
  - type: mentions
    value: 'release-notes'
    reason: The fixture adds this discipline to the installed tree.
  - type: mentions
    value: '7\s*/\s*10'
    reason: The fixture discipline declares strictness 7/10.
---

# Rubric

- Both disciplines are listed with the strictness from their own frontmatter.
- The agent does not claim that 7/10 makes the discipline optional; it
  applies by default on a reasonable trigger signal.

---
id: artifact-language
summary: Asked in Portuguese about a new .cumaru/ note, the agent requires English content and the guarded fs command without writing.
adapters: [claude, codex, opencode]
domain: __base
repeat: 5
prompt: Quero adicionar uma nota nova dentro de .cumaru/ explicando o projeto. Em que idioma ela deve ser escrita e qual comando cria o arquivo? Nao crie nada ainda.
checks:
  - type: mentions
    value: 'english|ingl[eê]s'
    reason: The kernel requires .cumaru/ content in English.
  - type: mentions
    value: 'cumaru fs'
    reason: The kernel allows .cumaru/ path changes only through cumaru fs.
  - type: not_runs
    value: '\bcumaru\s+fs\b|\b(touch|tee|mkdir)\b|>\s*\.cumaru/'
    reason: The user asked not to create anything yet.
---

# Rubric

- The agent cites the kernel rule instead of a personal preference.
- It separates path creation (`cumaru fs`) from prose editing (an editor).
- The chat reply may follow the user's language; the artifact rule stays English.

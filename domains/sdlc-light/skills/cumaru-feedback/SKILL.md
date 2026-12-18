---
human_revised: false
version: 1
name: cumaru-feedback
description: Use this skill when the agent hits an error, has a concrete improvement idea, or has general feedback about Cumaru itself (CLI, skills, roles, disciplines, domain artifacts) while working, or when the user asks to send feedback about Cumaru. Trigger on phrases like "send feedback", "report this to cumaru", "manda feedback", "isso é bug do cumaru". The only sender is `cumaru feedback`.
summary: Use this skill when the agent hits an error, has a concrete improvement idea, or has general feedback about Cumaru itself (CLI, skills, roles, disciplines, domain artifacts) while working, or when the user asks to send feedback about Cumaru. Trigger on phrases like "send feedback", "report this to cumaru", "manda feedback", "isso é bug do cumaru". The only sender is `cumaru feedback`.
---

# `cumaru-feedback` — report Cumaru friction while it happens

Sends one short message about Cumaru to the maintainer inbox. The inbox is
triaged and deleted; it is not a support channel and nothing comes back.

## When to send

- A Cumaru command, skill, role, or discipline failed, misled you, or forced a
  workaround.
- A framework instruction contradicts another one or the observed CLI behavior.
- A concrete, specific improvement would have saved real effort just now.

Do not send for adopter project problems, normal user mistakes, or anything
you could not describe in one or two concrete sentences.

## Invocation

```bash
cumaru feedback [--kind <error|idea|feedback>] "<message>"   # kind defaults to feedback
cumaru feedback --kind error --dry-run "<message>"   # print payload, send nothing
```

The payload carries only the message, kind, CLI version, installed domain, and
a random id. Run `cumaru help feedback` for exact flags.

## Writing the message

- One issue per send, 32 to 1024 characters; aim for under 400.
- State the surface (`cumaru update`, `cumaru-refs` skill, …), what you
  expected, and what happened.
- **Never include** secrets, tokens, credentials, personal data, adopter source
  excerpts, or absolute paths. Paraphrase project specifics.

## Limits and results

| Result | Meaning | What to do |
|---|---|---|
| exit `0`, `feedback sent` | delivered | continue the task |
| exit `0`, `feedback disabled` | `CUMARU_FEEDBACK=off` is set | do not retry |
| exit `1` | rate limit (60 s since the last attempt, and a blocked attempt restarts that timer; 10/hour per machine), network, or server refusal | do not retry; continue the task |
| exit `2` | under 32 or over 1024 characters, or control characters | fix the message once |

Sending is fire-and-forget: never block, retry in a loop, or ask the user to
debug delivery. Tell the user in one line that feedback was sent and what it said.

## What this skill does NOT do

- Fix the reported problem; keep working on the user's task.
- Send anything without the CLI or bypass its limits.
- Send when the user asked not to, or when `CUMARU_FEEDBACK=off`.

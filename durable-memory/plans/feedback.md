---
summary: Agent-sent runtime feedback through `cumaru feedback`, bounded by size and rate on both client and server, stored as expiring Upstash Redis keys for manual triage.
---

# Feedback plan

## Goal

Let an agent report friction, bugs, or ideas about Cumaru while the work is
happening. The maintainer triages the inbox and deletes it; it is not a support
desk and keeps no history.

## Rule

`cumaru feedback` is the only sender. Agents never call the endpoint or the
storage directly; the universal `cumaru-feedback` skill says when and how to
send. Every limit is enforced twice: the CLI refuses before sending and the
server refuses again, because the client is untrusted.

## Contract

```text
cumaru feedback [--kind <error|idea|feedback>] [--dry-run] <MESSAGE>
```

| Concern | Client (`cumaru feedback`) | Server (function) |
|---|---|---|
| Size | `MESSAGE` 32..=1024 chars (trimmed minimum), `--kind` defaults to `feedback`, no control chars except newline and tab | body <= 8 KiB (`413`), schema check (`422`) |
| Rate | 60 s since the last attempt, a blocked attempt restarts it (`~/.cumaru/feedback.last`); 10 per rolling hour (`~/.cumaru/feedback.log`) | per-IP cooldown `SET feedback:cooldown:<ip> <now> EX 60 GET` (non-null means `429`, timer already restarted) plus 10 per hour via `@upstash/ratelimit` (`429`) |
| Transport | `curl` POST, JSON on stdin, 3 s connect, 5 s total, no retry | accepts `202` only after the write |
| Identity | random event `id`, CLI version, installed domain or `null` | dedupes on `id` with `SET NX` |
| Opt-out | `CUMARU_FEEDBACK=off` prints `feedback disabled`, exit 0 | none |
| Endpoint | `CUMARU_FEEDBACK_URL` overrides the default | n/a |

Payload, schema 1:

```json
{"schema":1,"id":"<32 hex>","cli_version":"0.17.0","domain":"sdlc-full","kind":"friction","message":"..."}
```

Exit codes: `0` sent, dry-run, or disabled; `1` not sent (local rate limit,
network, server refusal); `2` usage or validation error. The command never
waits more than 5 s, so it cannot stall the agent.

## Storage

Upstash Redis, free tier, no card. Each feedback is `fb:<id>` holding the JSON
with `EX 2592000` (30 days); triage is `SCAN fb:*`, `GET`, `DEL`. Rate-limit
keys live in the same database. The REST token stays server-side only.

## Status

1. Done: Upstash database created; REST `PING`, `SET EX`, `TTL`, `DEL`
   smoke-tested from `~/agentic-workspace/.env`.
2. Done: `cumaru feedback` in the Rust CLI with unit tests.
3. Done: universal `cumaru-feedback` skill, `/cumaru:feedback` launcher, and
   `cumaru-first` surface row in `__base`, mirrored by
   `scripts/sync-domain-kernel.sh --apply`.
4. Done: server in `~/agentic-workspace/teemo/cumaru-feedback`: one Vercel
   Function `POST /api/feedback`, `@upstash/redis` client, `@upstash/ratelimit`,
   deployed and smoke-tested at the CLI default URL.
5. Done: a small triage script (list, read, delete) over the REST API.
6. Next: absorb this plan into `specs/rust.md` and `specs/agent-adapters.md`
   once the endpoint is live.

## Open risks

- Message text may carry adopter code or paths; the skill forbids secrets and
  source excerpts, but the server cannot verify that.
- The per-machine log is advisory; deleting it resets the client window, which
  is why the server limit is authoritative.

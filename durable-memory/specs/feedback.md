---
name: feedback-specification
description: "Agent-sent runtime feedback through `cumaru feedback`, bounded on client and server, stored as expiring Redis keys for manual triage"
type: project
status: implemented
version: 1
---

# Feedback specification

## Purpose

Lets an agent report an error, an idea, or general feedback about Cumaru while
work is happening. The universal `cumaru-feedback` skill decides when to send;
`cumaru feedback` is the only sender. The maintainer triages the inbox and
deletes it; it is not a support channel and keeps no history.

## Public surface

```text
cumaru feedback [--kind <error|idea|feedback>] [--dry-run] <MESSAGE>
/cumaru:feedback <arguments>  # Generic
/cumaru/feedback <arguments>  # OpenCode
POST https://cumaru-feedback.vercel.app/api/feedback
```

Environment: `CUMARU_FEEDBACK=off` disables sending; `CUMARU_FEEDBACK_URL`
overrides the endpoint.

## Invariants

1. Every limit is enforced on the client and again on the server; the server is
   authoritative because the client and its local files are untrusted.
2. `MESSAGE` has 32 to 1024 characters (minimum counted after trim) and no
   control characters except newline and tab; `--kind` defaults to `feedback`.
3. A send never waits more than 5 s and never retries, so it cannot stall the
   agent.
4. An attempt inside 60 s of the previous attempt is refused and restarts the
   60 s timer; at most 10 sends pass per rolling hour.
5. Validation failures, `--dry-run`, and `CUMARU_FEEDBACK=off` send nothing and
   record nothing.
6. The payload carries only the message, kind, CLI version, installed domain or
   `null`, and a random id; the storage token never leaves the server.

## Inputs and ownership

| Input or surface | Owner | Contract |
|---|---|---|
| `MESSAGE`, `--kind` | agent | Validated locally before any network call. |
| `.cumaru/config.yaml` | adopter | Read only for the installed domain; absence yields `null`. |
| `~/.cumaru/feedback.last` | CLI | Latest attempt stamp; rewritten on every send and every interval refusal. |
| `~/.cumaru/feedback.log` | CLI | Successful send stamps inside the rolling hour; pruned on each send. |
| `fb:<id>` in Upstash Redis | server | JSON plus `received_at`, `SET NX EX 2592000` (30 days). |
| `feedback:cooldown:<ip>`, `feedback:ratelimit:*` | server | Per-IP cooldown and hourly window. |

Payload, schema 1:

```json
{"schema":1,"id":"<32 hex>","cli_version":"0.18.1","domain":"sdlc-full","kind":"feedback","message":"..."}
```

## Execution

### Preflight

1. Validate `MESSAGE` length and characters; failure exits `2`.
2. Read the installed domain from `.cumaru/config.yaml`, if any.
3. Build the payload with a random 32-hex `id`.

### Dry-run

1. `--dry-run` prints the payload and exits `0`.
2. No network call, no file under `~/.cumaru/` is touched.

### Apply

1. `CUMARU_FEEDBACK=off` prints `feedback disabled` and exits `0`.
2. Refuse when 10 sends already fall inside the rolling hour.
3. Refuse when `feedback.last` is less than 60 s old, rewriting it with now.
4. POST the JSON on stdin through `curl` (3 s connect, 5 s total).
5. On `200`, `201`, or `202`, append the send to `feedback.log`, rewrite
   `feedback.last`, and print `feedback sent`.

Server order: body over 8 KiB is `413`; strict schema failure is `422`;
`SET feedback:cooldown:<ip> <next-release> EX 60 GET` returning non-null is
`429` with `Retry-After: 60`; the hourly `@upstash/ratelimit` window (timeout
`0`, no fail-open) is `429`; otherwise `SET fb:<id> NX EX 2592000` and `202`.

## Failure contract

| Condition | Status | Mutation |
|---|---:|---|
| Message too short, too long, or with control characters | `2` | none |
| Missing or invalid flag | `2` | none |
| Hourly local limit reached | `1` | none |
| Inside the 60 s interval | `1` | `feedback.last` restarted |
| Network failure, `413`, `422`, `429`, or other status | `1` | none |
| Sent, dry-run, or disabled | `0` | send recorded only when sent |

## Transaction and recovery

No lock: two concurrent invocations may both pass the local checks; the server
cooldown, which is atomic per IP, rejects the second. Deleting the local files
resets only the client limits. Several machines behind one IP share the server
cooldown.

## Implementation map

| Script or artifact | Responsibility |
|---|---|
| `src/commands/feedback.rs` | Arguments, validation, local limits, payload, and `curl` transport. |
| `domains/__base/skills/cumaru-feedback/SKILL.md` | When to send, message hygiene, and result handling. |
| `domains/__base/commands/cumaru/feedback.md` | Slash launcher for the skill. |
| `~/agentic-workspace/teemo/cumaru-feedback` | Separate server repository: Vercel Function, Redis client, triage script. |

## Principal methods

| Method | Contract |
|---|---|
| `validate` | Trimmed minimum 32, maximum 1024 characters, no control characters except newline and tab. |
| `too_soon` | True when the latest attempt is under 60 s old or in the future. |
| `recent_sends` | Send stamps inside the rolling hour; malformed lines are ignored. |
| `send` | Bounded `curl` POST mapping HTTP status to one-line errors. |

## Regression coverage

| Test | Covered behavior |
|---|---|
| `src/commands/feedback.rs` unit tests | Bounds, control characters, payload fields and unique ids, interval and timer file, hourly pruning. |
| `tests/native/catalogs_spec.sh` | Command, skill, and launcher appear in README, kernel map, and install docs. |
| `tests/spec/contracts/command_skill_launchers_spec.sh` | Launcher forwards arguments to the namesake skill. |

## Verification

```bash
cargo test --release feedback
bash tests/run.sh
```

## References

- `src/commands/feedback.rs`
- `domains/__base/skills/cumaru-feedback/SKILL.md`
- [Rust bootstrap](rust.md)
- [Sync domain kernel](sync-domain-kernel.md)

# durable-memory/issues — issue index

Issues follow [`_issue_template.md`](_issue_template.md).

This directory holds open issues only. Completed issues are removed once their
invariants are absorbed into `durable-memory/specs/`, which is the durable single
source of truth; Git history keeps the retired records. New issues continue
from 187.

## Open issues

| Issue | Priority | Description |
|---|---|---|
| [142](issue_142.md) | medium | Verify Homebrew installation on every supported platform |
| [186](issue_186.md) | medium | Add a Kimi Code CLI agent adapter |
| [188](issue_188.md) | medium | Route installed OpenCode knowledge reads through the CLI |

## Notes

- Spec realignment (145, children 147–160, and 144) is closed and the jq
  validators are removed; 172–174 closed every behavior that had lost
  a native owner. Historical Bash deltas live in
  each capability spec's `Differences from the retired Bash CLI` section,
  indexed from [`../specs/rust.md`](../specs/rust.md#port-status).
- The legacy ports split out of issue 139 (179–182, 184) are closed; the
  [native inventory](../../tests/native/README.md) records where each legacy
  file's cases now run or why they were retired.
- [142](issue_142.md) is the known limit recorded in
  [`../specs/rust.md`](../specs/rust.md#homebrew-distribution).
- The completed native skill/README review is recorded in
  [`../specs/skill-cli-contracts.md`](../specs/skill-cli-contracts.md).

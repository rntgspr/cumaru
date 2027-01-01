# LLM comprehension bench

Opt-in scenario scripts that measure what an agent understands after Cumaru
bootstrap. The contract and its limits live in the
[testing spec](../../durable-memory/specs/testing.md#llm-comprehension-bench).

This directory is never selected by `tests/run.sh` or CI. Results are pass
rates over repeated runs, not pass/fail proofs.

## Run

```bash
bash tests/llms/run.sh                                   # every scenario, every listed adapter
bash tests/llms/run.sh --scenario active-disciplines --adapter claude --repeat 1
```

| Option | Effect |
|---|---|
| `--scenario ID` | Runs only this scenario; repeatable. |
| `--adapter NAME` | Runs only this adapter (`claude`, `codex`, `opencode`); repeatable. |
| `--repeat N` | Overrides each scenario's `repeat`. |
| `--model NAME` | Passes `--model NAME` to every adapter CLI. |
| `--timeout SECONDS` | Bounds each agent run (default 300). |
| `--keep` | Keeps the scratch projects for inspection. |

Requirements: the local `cumaru` build in `PATH`, `jq`, `yq` (mikefarah v4),
`git`, `timeout`, and an authenticated adapter CLI. These are bench-only
dependencies; the Cumaru runtime still needs none of them.

A scratch project and OpenCode's `--standalone` mode do not isolate filesystem
access, global instructions, or skills. For an adopter-only baseline, run in
an isolated environment with only the fixture and benchmark credentials
available. Review raw transcripts before sharing them.

Each run installs the local checkout into a fresh scratch Git project through
`lib/curl-local.sh`, which serves the installer's GitHub reads from this working
tree and refuses every other URL. Output goes to `results/<UTC stamp>/`
(ignored by Git):

| File | Content |
|---|---|
| `summary.md` | Pass rate per scenario, control, and adapter, plus source revision. |
| `results.jsonl` | One record per run with status, model, and failed checks. |
| `<scenario>/<adapter>-<n>.raw.jsonl` | Raw adapter event stream (`.err` holds stderr). |
| `<scenario>/<adapter>-<n>.json` | Normalized `{answer, model, commands, reads}`; native grep/glob tools appear in `commands` as `<tool> <pattern> <path>`. |

## Scenario format

Each `scenarios/<id>.md` file has YAML frontmatter, which is the machine
contract, and a body, which is the human review rubric.

| Key | Required | Meaning |
|---|---|---|
| `id` | yes | Kebab-case identifier; equals the file basename. |
| `summary` | yes | One-line description of the observed comprehension. |
| `control` | no | `positive` (default) should pass; `negative` should reach 0%. |
| `adapters` | yes | Subset of `claude`, `codex`, `opencode` to run against. |
| `domain` | yes | Domain passed to `cumaru install --domain`. |
| `repeat` | yes | Runs per adapter and model; the pass rate is computed over them. |
| `fixture` | no | Ordered edits applied to the installed scratch project before the run. |
| `prompt` | yes | Exact first user message of a fresh context. |
| `checks` | yes | Objective checks evaluated on every run. |

### Fixture edits

Each `fixture` entry has one key:

- `remove: <project-relative path>` deletes the path.
- `write: {path: <path>, content: <text>}` creates or replaces a file.
- `copy: {from: <dir>, to: <path>}` merges the versioned tree `fixtures/<dir>/`
  into the project path.

`fixtures/knowledge/specs/` is a small `sdlc-light` spec tree with one unique
fact per file (refund approvals, token rotation, push batching, and a runbook
whose recovery objectives sit in one of twelve sections). The `search-*`
scenarios ask for evidence without naming Cumaru or giving the file path.
They check the [search recipe](../../domains/__base/skills/cumaru-search/SKILL.md):
`context` for concepts and exact terms, `tree` for structural summaries, `map`
for section selectors, and `get` for file or section content. If `context`
fails, use bounded `tree` discovery. If the CLI cannot retrieve the evidence,
report the gap.

Any agent-initiated direct read or raw search of the installed tree violates
this rubric, even after a CLI call, even for a known path, and even if the
adapter denies the attempt. Adapter-managed bootstrap and normal tools for
paths outside the tree (such as `src/` and native skill directories) are not
violations. Path-based checks flag common calls targeting the default fixture
root `.cumaru/`; review the raw trace for broad searches that touch the tree,
implicit paths, successful evidence retrieval, and call order. This bench
measures agent choices, not [adapter enforcement](../../docs/agent-adapters.md#opencode-v2).

### Checks

Each `checks` entry has a `type`, a `value`, and an optional `reason`.

| Type | Passes when |
|---|---|
| `mentions` | The final answer matches the case-insensitive regex `value`. |
| `not_mentions` | The final answer does not match `value`. |
| `reads` | A read path or an executed command matches the regex `value`. |
| `not_reads` | No read path or executed command matches the regex `value`. |
| `runs` | An executed shell command matches the regex `value`. |
| `first_runs` | Among commands matching the regex `among`, the first one also matches `value` (or none matches `among`). |
| `not_runs` | No executed shell command matches the regex `value`. |

A run passes only when every check passes. A run whose agent exits non-zero or
times out, returns an empty answer, or has a check that cannot be evaluated is
`error`; a missing adapter CLI is `skipped`, never `passed`.

## Rubric

The body lists what a reviewer judges that the checks cannot: correctness of
explanations, invented facts, and tone. Rubric results are recorded by hand
next to the run's `summary.md`.

---
name: testing-specification
description: "Current contract for retained ShellSpec reference, Ubuntu native CI, and manual real-project benches."
type: project
status: implemented
version: 9
---

# Testing specification

## Purpose

The native test system combines Rust unit tests beside implementations with
selected ShellSpec process regressions and source-independent artifact contracts.
The complete legacy-file disposition and outstanding port gaps are canonical in
[the native inventory](../../tests/native/README.md); remaining ports are tracked
by issues 181, 182, and 184.

Main and pull-request CI run lint only. Before tagging, run the Rust and
ShellSpec suites locally; the tag-triggered release workflow builds and smokes
all target assets, then runs the selected process suite against the Linux
x86_64 release binary in default and randomized order. Unselected ShellSpec
scenarios retain the deleted Bash CLI contract and cannot run unchanged. The
[Rust specification](rust.md#regression-coverage) records the native unit scope.

## Public surface

`tests/run.sh` selects `tests/native/` and five reviewed artifact suites, never
the entire legacy directory. It requires an actual absolute executable path
(`CUMARU_TEST_BINARY`, default `target/release/cumaru`) and fails with a build
instruction when absent. Every process fixture isolates HOME and project state;
the closed cURL stub permits only one main identity/inventory and SHA-pinned raw
source reads. Unknown URLs fail without real network access. No deprecated CLI
module, actual home cache, inference service or global installer is invoked.
`--ci` emits TAP and `--random` reorders the same selection. Historical Bash
details are confined to [Differences](#differences-from-the-retired-bash-cli).

```text
bash tests/run.sh
bash tests/run.sh --ci
bash tests/run.sh --random
.github/workflows/tests.yml
```

## Invariants

1. `tests/run.sh` is the canonical non-interactive entry point and requires
   ShellSpec 0.28+.
2. Every example is isolated and may pass independently or in random order;
   no example may depend on state left by another.
3. Fixtures under `tests/fixtures/` are framework-neutral and are not regenerated
   by test execution.
4. `tests/run.sh` invokes no LLM, agent harness, or provider API. Outside that
   suite, opt-in [OpenCode runtime tests](agent-adapters.md#verification) run
   against a scripted loopback provider, not an LLM. The comprehension bench
   under `tests/llms/` separately runs a real model.

## Inputs and ownership

| Input or surface | Owner | Contract |
|---|---|---|
| `tests/native/*.sh` | framework | Selected native process scenarios with their helpers and closed cURL stub. |
| `tests/spec/**/*.sh` | framework | Legacy ShellSpec reference; only five reviewed artifact suites are selected. |
| `tests/fixtures/` | framework | Stable reusable inputs; tests copy rather than mutate canonical fixtures. |
| `tests/report/` | generated | Ignored ShellSpec output. |
| Real bench project | maintainer | Git history remains read-only; install artifacts may be reset during the cycle. |
| `tests/llms/` | framework | Opt-in LLM comprehension scenarios, runner, and local-source cURL shim; never selected by `tests/run.sh`. |
| `tests/llms/results/` | generated | Ignored bench transcripts, normalized runs, and pass-rate summaries. |
| `.github/workflows/tests.yml` | framework | Lint only on main pushes and pull requests: domain mirrors, Rust formatting, and shell syntax. The maintainer runs `cargo test` and `tests/run.sh` locally before tagging; `release.yml` runs unit tests on Ubuntu x86_64 first, then builds each target, reruns the default/random process regressions against the built Linux x86_64 asset, and publishes only when they pass. |

## Execution

### Preflight

1. Selected native regressions require ShellSpec, Bash, Git, and ordinary POSIX
   fixture tools.
2. Examples create private temporary state and register cleanup through
   ShellSpec hooks/helpers.

### Preview

There is no test-runner dry-run. Product dry-run contracts are tested by
snapshotting every managed surface and proving byte and metadata non-mutation.

### Apply

1. Local `bash tests/run.sh` executes ShellSpec with documentation formatting.
2. `bash tests/run.sh --ci` executes the same discovered examples with TAP.
3. `bash tests/run.sh --random` verifies order independence for the same selected
   suite. Its environment script routes ShellSpec 0.28.1's example list to the
   harness temporary directory instead of the repository root.

## Manual bench

1. Use a real project, not a throwaway temporary repository.
2. Run `cumaru uninstall --yes`, then verify `.cumaru/` is absent.
3. Run the project install with the intended domain/adapter.
4. Exercise the changed command or workflow and run `cumaru doctor`.
5. Leave the bench installed; the next cycle starts by uninstalling it.
6. Do not commit or otherwise mutate the bench repository's Git history.

The destructive machine-global `cumaru upgrade` is excluded from both automated
and routine manual verification unless explicitly authorized.

## LLM comprehension bench

The bench measures what an agent understands after bootstrap, which no
deterministic test can prove. Its scenario format, checks, and options are
documented in [`tests/llms/README.md`](../../tests/llms/README.md).

1. It is manual and opt-in: `bash tests/llms/run.sh`. CI and `tests/run.sh` never
   select it, so Invariant 4 holds for the deterministic suite.
2. Each run installs the local checkout into a fresh scratch Git project; the cURL
   shim serves only the installer's GitHub source URLs from the working tree.
3. Each scenario runs headless per adapter (`claude -p`, `codex exec`, `opencode
   run`) for `repeat` runs. A run passes only when every objective check passes;
   a missing adapter CLI is `skipped`, and an agent failure or timeout is `error`.
4. Results are pass rates, not proofs. Agents are non-deterministic, each run
   costs provider tokens, and a model change invalidates earlier baselines.
5. Negative controls (`control: negative`) remove required tree content and must
   reach 0%; a higher rate means the checks cannot detect a broken tree.
6. Agents inherit the runner environment and can load global instructions,
   hooks, and skills. OpenCode `--standalone` isolates the server, not the
   filesystem or credentials. An adopter-only baseline requires a separate
   environment exposing only the fixture and benchmark credentials. Codex
   project configuration (including hooks) stays untrusted, so those runs see
   only `AGENTS.md` and skills.
7. `cumaru context` ranks with whatever encoder the maintainer selected and enabled
   globally (`~/.config/cumaru.json` and `~/.cumaru/`), or the lightweight backend; search scenarios therefore depend
   on that state, and a backend change invalidates earlier baselines.
8. Rubric judgments in each scenario body stay manual; the test scope audit forbids
   AI-backed tests in the deterministic suite.

## Failure contract

| Condition | Status | Mutation |
|---|---:|---|
| Unknown `tests/run.sh` argument | `2` | none |
| ShellSpec unavailable | `1` | none |
| Any failing example | nonzero | temporary state cleaned; canonical fixtures unchanged |
| CI superseded on the same workflow/ref | cancelled | newer run continues |

## Transaction and recovery

Tests that exercise managed-surface snapshots compare filesystem content, type,
mode, and symlink targets where contract-relevant. Update tests assert warned
non-Git mutation, dirty-Git rejection, direct mutation behavior, and absence of
project-local lock/staging/backup/recovery debris.

## Implementation map

| Script or artifact | Responsibility |
|---|---|
| [`../../tests/run.sh`](../../tests/run.sh) | Argument validation, binary resolution, and local/TAP/random ShellSpec dispatch of the reviewed selection. |
| [`../../.shellspec`](../../.shellspec) | ShellSpec repository configuration. |
| [`../../tests/native/helpers.sh`](../../tests/native/helpers.sh), [`../../tests/native/curl-stub.sh`](../../tests/native/curl-stub.sh) | Per-example project/HOME isolation and the closed main-SHA source stub. |
| [`../../tests/spec/spec_helper.sh`](../../tests/spec/spec_helper.sh) | Shared initialization for the selected artifact suites. |
| [`../../.github/workflows/tests.yml`](../../.github/workflows/tests.yml) | Push/pull-request lint: triggers, concurrency, mirrors, formatting, and shell syntax. |

## Principal methods

| Method | Contract |
|---|---|
| `tests/run.sh` | Accept optional `--ci` or `--random`; execute only the reviewed native/artifact selection. |
| ShellSpec `Before`/`After` hooks | Establish and clean isolated per-example state. |
| Integration/update helpers | Copy fixtures, invoke production CLI, and compare streams/snapshots. |

## Regression coverage

Native Rust unit tests and their current scope are recorded in the
[Rust CLI specification](rust.md#regression-coverage). They run separately
through `cargo test`; selected native process scenarios exercise actual CLI
streams/status, safe partial output, four adapters, preview/config non-mutation,
update/clear ownership and opaque body preservation, Git recovery and source
failures. Retained unselected scenarios still require a deliberate port.
Unit-test fixtures and runtime staging names take their unique suffix from
`paths::nonce()` (wall-clock nanoseconds plus a process-wide counter), so
parallel tests in one clock tick never share a directory (issue 185).
The current native suite has 82 routine unit tests and one ignored prepared-model
smoke, separately exercised as recorded in [context and models](context.md).
The selected harness has 64 process cases and 18 artifact cases. Local macOS ARM
verification uses ShellSpec 0.28.1/Bash 3.2. Disposable mutation wrappers for wrong
status, stream routing, unsafe acceptance and copy source loss each fail the
reused fs regressions. No production binary was changed. Default/random execution
and missing-binary/legacy-invocation diagnostics are checked separately. Remote CI
execution requires publication; local success does not establish complete legacy
parity, Linux behavior or permission to delete unselected `src/` consumers.

| Test | Covered behavior |
|---|---|
| [`../../tests/native/navigation_spec.sh`](../../tests/native/navigation_spec.sh) | Tree/map/get output, targets, partial results, and removed options. |
| [`../../tests/native/fs_spec.sh`](../../tests/native/fs_spec.sh) | Every fs verb, containment, preservation, arity, and symlink policy. |
| [`../../tests/native/coverage_spec.sh`](../../tests/native/coverage_spec.sh) | Buckets, strict status, mode conflict, and byte preservation. |
| [`../../tests/native/lifecycle_spec.sh`](../../tests/native/lifecycle_spec.sh) | Install, update, selectors, clear, Git recovery, uninstall, doctor warm, and drift cache. |
| [`../../tests/native/model_spec.sh`](../../tests/native/model_spec.sh) | Offline release, retained artifacts and lightweight fallback, failed pull preservation, unsafe markers, and CLI arguments. Encoder inference remains an opt-in smoke. |
| [`../../tests/native/update_tags_replay_spec.sh`](../../tests/native/update_tags_replay_spec.sh) | Every `fixtures/update-tags/` merge and rejection through `cumaru update`. |
| [`../../tests/native/preservation_spec.sh`](../../tests/native/preservation_spec.sh) | Version gate, tracker provenance, Git baselines, postcheck failure, no-op, and wildcard ownership. |
| [`../../tests/native/doctor_spec.sh`](../../tests/native/doctor_spec.sh) | Doctor health matrix, preflight refusals, newer-reference drift, workflow graphs, and discipline metadata. |
| [`../../tests/native/disciplines_required_spec.sh`](../../tests/native/disciplines_required_spec.sh) | Doctor errors on a missing universal or domain-declared discipline and accepts undeclared adopter disciplines. |
| [`../../tests/native/installer_spec.sh`](../../tests/native/installer_spec.sh) | Scratch installer publication, failure, and SHA256SUMS gating, plus the whole README install block: download or installer failure fails the block without running an older `cumaru` on `PATH`, success checks the new binary, and the temporary installer is always removed. |
| [`../../tests/native/version_migrate_spec.sh`](../../tests/native/version_migrate_spec.sh) | Version drift statuses and read-only, repeatable migrate delivery. |
| [`../../tests/native/graph_spec.sh`](../../tests/native/graph_spec.sh) | Configured graph rules: duplicate alias and superseded without successor fail; one-sided edge and disputed node warn; intact graph and rule-free domain stay clean without writes. |
| [`../../tests/native/context_modes_spec.sh`](../../tests/native/context_modes_spec.sh) | Silent agent mode versus `--cli` for ranking, invalid config, and `meta.context` exclusions; scoped and full `--reset` without an encoder. |
| [`../../tests/native/cumaru_root_spec.sh`](../../tests/native/cumaru_root_spec.sh) | `CUMARU_ROOT` renamed-tree lifecycle, prefixed hooks, and selector rejection before any write. |
| [`../../tests/native/catalogs_spec.sh`](../../tests/native/catalogs_spec.sh) | README, install docs, and kernel map against `cumaru --help`; help routes; kernel mirror divergence and one-apply convergence. |
| [`../../tests/native/focus_domain_spec.sh`](../../tests/native/focus_domain_spec.sh) | Focus directive and source-scan leaves stay doctor-healthy; `cumaru-sources` per adapter. |
| [`../../tests/native/iac_domain_spec.sh`](../../tests/native/iac_domain_spec.sh) | IaC topology area with its bootstrap working note under doctor; topology-shaped templates. |
| [`../../tests/native/design_domain_spec.sh`](../../tests/native/design_domain_spec.sh) | Design as Code bootstrap note at its concern destination through native tree and doctor. |
| [`../../tests/native/repo_context_spec.sh`](../../tests/native/repo_context_spec.sh) | Repository-local context loader (issue 040, adapted scope): startup-set order and uniqueness, on-demand exclusion, atomic budget and missing-file failure, identical output from nested directories, and byte-identical session and prompt payloads from the Codex and Claude entry points. No model runs. |
| [`../../tests/native/edges_spec.sh`](../../tests/native/edges_spec.sh) | Tree path/symlink/YAML summary edges, CRLF map and tree, coverage foreign and outside-host rows, and byte-stable update previews for every adapter. |
| [`../../tests/native/adapter_state_spec.sh`](../../tests/native/adapter_state_spec.sh) | Malformed per-adapter native state across refresh, clear, uninstall, and install. |
| [`../../tests/native/schema_tree_spec.sh`](../../tests/native/schema_tree_spec.sh) | Config schema refusals, unsafe tree resolution, missing required entries, and `update config` reconciliation previews. |
| [`../../tests/native/adapter_switch_spec.sh`](../../tests/native/adapter_switch_spec.sh) | Codex-to-Claude switch, clear, and uninstall for every distributed domain. |
| `tests/native/*_domain_spec.sh` | Domain-specific installed contracts. |
| Eight selected `tests/spec/contracts/` suites | Source-independent artifact contracts. |

The [native regression inventory](../../tests/native/README.md) is canonical for
which legacy scenarios are reused, adapted, remaining, or retired.

## Design workflow verification

Selected by `tests/run.sh`.
`tests/spec/contracts/design_artifacts_spec.sh` resolves domain-owned skill and
template dependencies and checks entity metadata against config.
`tests/native/design_domain_spec.sh` installs the domain and proves an authored
bootstrap note at its concern destination is navigable and doctor-healthy.

Independent forward evaluation of the design recipes checks realistic acceptance,
review, source-refresh, and cleanup decisions. It is semantic evaluation, not an
automated tracker-to-browser-to-absorption test. Completion evidence for issues
046–048 distinguishes these boundaries and records actual runner availability.

## Test scope audit

Recorded 2026-12-08 (issue 065). The selected suite stays deterministic and
offline: no LLM, agent harness, or provider API runs; remote reads hit the cURL
stub only.

| Layer | Protects | Assertion type |
|---|---|---|
| Rust units (`cargo test`) | Parsing, schema/config rules, selector resolution, tag and reference mechanics, staging names | Behavior |
| `tests/native/*_spec.sh` | Binary streams, status codes, byte preservation, adapters, update/uninstall ownership, doctor contracts, domain installs | Black-box behavior |
| Selected `tests/spec/contracts/` suites | Skill/launcher distribution, declared dependencies, template metadata, written lifecycle and ownership contracts | Structure plus documented policy text |

Skill tests prove distribution (installed per adapter), structure (launcher to
namesake skill, declared dependencies resolve), or a documented policy phrase.
They never prove an agent follows the skill; semantic compliance stays manual
review. Wording assertions are kept only where the text is itself the
contract (guardrails, ownership, completion gates); help-layout and removed-CLI
wording checks were retired with the Bash CLI.

Before/after for this audit: `tests/run.sh --ci` went from 282 to 345
examples (about 200 s locally). Growth comes from ported behavior (catalog and
kernel-sync correspondence, edge inputs, focus/IaC/Design installs, closed
`values` and placeholder detection); removed cases were Bash-CLI help layout,
parameter-multiplied duplicates, and suites whose behavior now runs natively,
each recorded in the [native inventory](../../tests/native/README.md).

## Corrected workflow scenarios

Selected by `tests/run.sh`.
`tests/spec/contracts/workflow_scenarios_spec.sh` composes only the cross-step
boundaries not already owned by focused suites. It models a pre-dispatched Dev
task through canonical acceptance, task status, handoff evidence, and
Lead-owned DAG reconciliation for SDLC Full, IaC, and QA. Doctor failure
after a durable edit leaving every byte intact is owned by
`tests/native/doctor_spec.sh`.

The scenario suite does not execute an agent, browser, tracker, cloud provider,
Terraform provider, or external API. Semantic choices remain bounded contract
evaluation; deterministic installation, file transitions, checksums, and doctor
failure are automated. Focused suites remain authoritative for mixed tracker
provenance, template destinations, complete uninstall, malformed tags, and Git
recovery inventories.

## Differences from the retired Bash CLI

- The retired Bash CI ran the TAP suite on macOS 14 for Bash 3.2
  compatibility; no current CI job runs it.
- Unselected legacy scenarios still source deleted `src/*.sh` modules or need
  `jq`, `yq`, or `rg`; those are not native runtime dependencies.

## Known limit

The completed [native recipe review](skill-cli-contracts.md) records the 99-skill
inventory, launcher checks, and disposable offline CLI verification. It does not
replace the separate test-scope audit or claim live agent behavior was tested.

Skill tests assert local artifact structure, distribution, launchers, and some
written gates; they do not prove that an agent follows a skill in a real task.
The [test scope audit](#test-scope-audit) records the coverage map. Automated
tests remain deterministic and offline.

## Verification

```bash
bash tests/run.sh
bash tests/run.sh --ci
bash tests/run.sh --random
```

## References

- [`../../.github/workflows/tests.yml`](../../.github/workflows/tests.yml)
- [`../../docs/doctor.md`](../../docs/doctor.md)
- [`../../docs/install.md`](../../docs/install.md)
- [`../../docs/update.md`](../../docs/update.md)
- [`install-upgrade.md`](install-upgrade.md)

# Native regression inventory

`bash tests/run.sh [--ci|--random]` uses ShellSpec 0.28.1 as a process harness,
not as a Bash implementation dependency. It selects `tests/native/` and five
reviewed source-independent artifact suites. Native unit tests stay beside Rust
implementations. An absolute `CUMARU_TEST_BINARY` selects the executable; the
default is `target/release/cumaru`. No native test executes `src/*.sh`.

Each process example has a fresh project and HOME. A closed cURL stub serves
main identity, a complete checkout inventory, and raw files at one fixed SHA;
unknown URLs fail instead of reaching the network. `model_spec.sh` checks offline
release, retained artifacts/lightweight fallback, invalid-state preservation, and
CLI arguments. Fixtures use canonical temporary paths so cache safety does not
encounter macOS's `/var` symlink. Model downloads, encoder inference,
global installation, and real adopter mutations are outside this suite.
Git recovery/coverage cases initialize only their disposable project repositories.

## Legacy file disposition

Paths below are relative to `tests/spec/`. “Adapted” means the named subset is
exercised, not that every legacy example was ported. “Remaining” retains relevant
behavior that requires later native scenarios, owned by the issue named in its row.

| Legacy file | Disposition and current owner |
|---|---|
| `cli/fs_spec.sh` | Adapted in `native/fs_spec.sh`: all existing verb, containment, preservation, arity, symlink and retired-flow cases. Clap diagnostics replace Bash wording. |
| `cli/tree_spec.sh` | Adapted shallow TSV, file-parent/overlap, deep partial errors, length boundaries and containment in navigation. Retired domain/pillar filters and external yq requirements. `native/edges_spec.sh` covers UTF-8 names, tab/newline names rejected with quoted diagnostics, directory and outside-file symlinks rejected, and quoted, strip-folded, clip-folded and sequence summaries. |
| `cli/map_spec.sh` | Adapted exact-file literal headings, numeric ordering, partial unsafe/UTF-8 results. Retired rg dependency, H2-only format and domain/pillar filters. `native/edges_spec.sh` covers CRLF frontmatter and headings without carriage returns and literal pipe/backtick headings. |
| `cli/coverage_spec.sh` | Adapted covered/uncovered/stale/invalid/template buckets, strict status, mode conflict and byte preservation. `native/edges_spec.sh` covers a `coverage.source`-filtered foreign target and rows hosted outside the spec pillar, without byte changes. |
| `cli/doctor_spec.sh` | `native/doctor_spec.sh` covers healthy, warning-only (nested tags, missing instructions, 512-point summary), reported errors (unbalanced tag, unindexed directory, multiline and 513-point summary, missing frontmatter field and H1, discipline strictness), migrate and parse preflight refusals, and newer-reference drift. It also covers custom-domain schema-only drift and project-root `touched` classification (present, removed, missing, `.cumaru/` and parent-relative invalid). Tag help is retired: native help does not document touched rows; the rule lives in `docs/doctor.md`. `native/disciplines_required_spec.sh` fails `__base` and `sdlc-light` installs missing `cumaru-first` or a `domain.md`-declared discipline, and keeps intact and adopter-extra installs clean. |
| `cli/version_spec.sh` | Retired snapshot/VERSION installer behavior. Native version/release units cover separate identities/tag grammar. `native/installer_spec.sh` runs a scratch `src/install.sh` copy with a redirected prefix and stubbed release: verified publication, 404 preserving state, and missing, malformed, duplicate, or mismatched `SHA256SUMS` never executing the candidate; it also runs the whole README install block with `pipefail` off and an older `cumaru` on `PATH`: failed download and failed installer fail the block without running the old binary, success checks the new one, and the temporary installer is always removed. `native/version_migrate_spec.sh` covers up-to-date, outdated, ahead, and drift reports, and the no-adopter identity with no request. |
| `cli/support/helpers.sh` | Replaced by `native/helpers.sh`; legacy doctor helper directly sources `src/common.sh`. |
| `contracts/auxiliary_skills_spec.sh` | Reused unchanged: four source-independent artifact contracts. |
| `contracts/command_skill_launchers_spec.sh` | Reused unchanged: namesake/arguments, mirror and ordered role-bootstrap contracts. |
| `contracts/summarize_artifacts_spec.sh` | Reused five artifact cases; outdated CR/LF/tab wording adapted to current C0/DEL contract. |
| `contracts/terraform_skill_spec.sh` | Reused unchanged: three written inspection/authorization contracts. No Terraform execution. |
| `contracts/workflow_orchestrator_skill_spec.sh` | Reused unchanged: three written prerequisite/launcher contracts. No agent execution. |
| `contracts/bootstrap_spec.sh` | Removed. `native/domain_bootstrap_spec.sh` covers every-domain bodies, pillar/template naming, install-skill pointers, source-only delivery through install and update, base-before-domain and focus step order, read-only output, and the unknown-domain diagnostic. Retired `--from` and prose restatements. |
| `contracts/design_artifacts_spec.sh` | Selected by `tests/run.sh`: skill/template dependencies, entity metadata against config, metadata-drift and missing-target rejections, reference boundaries, plan context, and tracker provenance. The authored bootstrap smoke moved to `native/design_domain_spec.sh`; shared strictness is native (`preservation_spec.sh`, `doctor_spec.sh`); the IaC topology case moved to `native/iac_domain_spec.sh`. |
| `contracts/documented_contracts_spec.sh` | Selected by `tests/run.sh`. Bash help layout, removed-subcommand, and Bash `fs`/`doctor` invocations were removed; native suites own those behaviors (`fs_spec.sh`, `version_migrate_spec.sh`, `catalogs_spec.sh`). Remaining cases check written lifecycle, ownership, role, and absorption contracts. |
| `contracts/domain_kernel_sync_spec.sh` | Removed. `native/catalogs_spec.sh` covers divergence reporting without mutation, one-apply convergence with a no-op second apply, domain-owned preservation, the kernel command map against `cumaru --help`, and every help route. |
| `contracts/focus_templates_spec.sh` | Removed. `native/focus_domain_spec.sh` covers the directive template leaf, a source scan updating and creating threads under doctor, and `cumaru-sources` for every adapter (Claude and Codex have no launcher directory). Retired prose restatements. |
| `contracts/migrate_spec.sh` | Native migrate units already cover checkpoint order/resolution. `native/version_migrate_spec.sh` proves byte-identical read-only delivery across two runs and the no-adopter refusal. Retired `--from`, old source-module assertions and Bash help. |
| `contracts/public_catalogs_spec.sh` | Removed. `native/catalogs_spec.sh` matches README and the kernel map against `cumaru --help` (internal `hooks` excluded) and checks every domain, skill, and launcher in README/install docs. |
| `contracts/workflow_scenarios_spec.sh` | Selected by `tests/run.sh`. Cross-role written scenarios run as is; doctor-failure byte retention moved to `native/doctor_spec.sh`. |
| `contracts/spec_helper.sh` | Reused only by the five selected artifact suites; its deleted CLI path is never invoked. Remaining helpers belong to unported scenarios. |
| `integration/agent_adapters_spec.sh` | Adapted four stateless adapters, adopter-file uninstall preservation, codex hooks/instructions/skills refresh idempotence and offline clear. `native/adapter_state_spec.sh` rejects malformed instructions, hooks, and OpenCode state for every adapter across refresh, clear, uninstall, and install with exit 1, the named file, and unchanged bytes. `native/adapter_switch_spec.sh` switches every distributed domain from codex to claude, clears codex, and uninstalls, leaving no adapter files because a clear deletes a hooks file it empties. `native/kimi_adapter_spec.sh` covers the Kimi adapter's project marker gate, user-wide `config.toml` TOML merge/clear/uninstall preservation, and refresh idempotence. Rust adapter/artifact/install/uninstall units cover mechanics. |
| `integration/schema_spec.sh` | `native/schema_tree_spec.sh` refuses unknown top-level and metadata properties, retired `agent`, invalid `specification_dir` lists, invalid frontmatter declarations, and malformed YAML through doctor and update with status 1 and unchanged bytes. `update config` previews removed `x-*` and unknown properties, keeps adopter targets, adds source defaults, blocks permitted invalid values, names the malformed file, and rejects `--apply` with 2. Planner failure is retired with the jq planner. Bash validator internals and jq/yq runtime requirements are retired native contracts; the legacy suite was removed with the jq validators (issue 145), and sibling-wildcard conflicts are `src/config.rs` unit tests. |
| `integration/tree_resolution_spec.sh` | `native/schema_tree_spec.sh` covers unsafe path overrides, destination collision, symlinked destinations, renamed-pillar literal precedence, and a missing required literal reported inside doctor while update still refuses it. Rust config-tree units cover selectors and index exemption; legacy direct `_tree`/config calls are unselected. |
| `integration/workflow_graph_spec.sh` | `native/doctor_spec.sh` accepts an installed-skill graph and refuses absent skills, cycles, self and dangling dependencies with exact diagnostics. Rust doctor units cover the same validator. |
| `integration/support/integration_helpers.sh` | Unselected legacy CLI setup; no production dependency. |
| `update/content_spec.sh` | Adapted preview, framework prose replacement, opaque body and local-only preservation; `native/preservation_spec.sh` adds no-op apply and failed doctor postcheck publication. Missing source assets stay in `lifecycle_spec.sh`. |
| `update/dry_run_spec.sh` | Adapted ordinary/config previews with project snapshots. `native/edges_spec.sh` previews ordinary, `agent`, and `skills --with git` for Claude, Codex, and OpenCode with identical snapshots. |
| `update/transaction_spec.sh` | Adapted dirty/untracked Git refusal, warned non-Git apply, publication postcheck and preservation; `native/preservation_spec.sh` adds absent HEAD and ignored `.cumaru` baselines. Retired interruption replay: native publication has no staging state to resume. |
| `update/tags_spec.sh` | Adapted opaque body/orphan preservation and malformed edit refusal. `native/update_tags_replay_spec.sh` replays every `fixtures/update-tags/` scenario through `cumaru update` inside canonical role frontmatter; rejections assert native wording instead of `expected-error.txt`. |
| `update/v9_ownership_spec.sh` | `native/preservation_spec.sh` covers wildcard local-only retention and a source rename that adds the new path while keeping the old one. Native config-tree/update units cover explicit per-entry ownership. |
| `update/version_gate_spec.sh` | `native/preservation_spec.sh` refuses higher, lower, decimal, and other-domain main configs with status 1 and no mutation. Retired `--from` and legacy root version frontmatter. |
| `update/intake_tracker_spec.sh` | `native/preservation_spec.sh` keeps mixed Linear/Jira items byte-identical while sdlc-full, iac-basic, and qa-basic refresh their intake index idempotently. Retired legacy sole-registry reconciliation, owned by `cumaru migrate` prose. |
| `update/design_tracker_spec.sh` | `native/preservation_spec.sh` covers design-as-code briefs with the same contract. Retired legacy single-tracker reconciliation, owned by `cumaru migrate` prose. |
| `update/support/update_helpers.sh` | Replaced for selected cases by the closed main-SHA stub; unported legacy `--from` helpers remain unselected. |
| `spec_helper.sh` | Adapted executable resolution through `CUMARU_TEST_BINARY`; no redirect/wrapper recreates the deleted Bash CLI. |

The source-independent legacy suites test artifact structure/written policies,
not whether an LLM follows them. Broad wording/duplication cleanup belongs to
issue 065. Unselected legacy suites that source the removed Bash modules no longer
run; tag 0.10.0 keeps those modules as porting reference.

## Evidence

On 2026-10-05, the seven model activation/release cases brought the selected suite
to 64 native process cases and 18 artifact cases. Default and randomized execution
passed all 82 cases (24.29 and 26.93 seconds respectively). The initial model
fixture failures on macOS's `/var` alias were resolved by canonicalizing the
temporary root; production cache symlink protection remains unchanged. Real BGE
inference and retained-package reactivation were verified separately in disposable
caches as recorded in [the model specification](../../durable-memory/specs/context.md).

On macOS ARM, ShellSpec 0.28.1 with Bash 3.2 executes 57 native process cases plus
18 reused artifact cases. Default TAP and randomized execution passed all 75
cases; the random run completed in 20.14 seconds. Missing-binary and legacy
runner-argument probes returned the documented statuses 1 and 2.
Each native spec file also passed independently: fs 25, lifecycle 14, navigation
16 and coverage two cases. `random-env.sh` redirects the upstream harness's
randomized example list into its own temporary directory, leaving no root artifact.
Four disposable binary wrappers injected wrong exit codes, stderr-to-stdout
routing, unsafe-path acceptance and copy source loss; each caused fs regressions
to fail with harness status 101. The production executable was not modified.
Canonical fixtures are copied only. CI installs a pinned, SHA-256-verified harness
and runs the same default/random selection alongside Cargo tests; remote execution
requires publication of these changes and is not established by local results.

On 2026-11-30, `update_tags_replay_spec.sh` (14 cases) and `preservation_spec.sh`
(14 cases) brought the selected suite to 140 cases; default TAP and randomized
execution both passed all 140. A pre-change build failed only the orphan-tag
replay, which exposed a doubled blank line after frontmatter; the version gate
cases exposed main version drift reported as a local schema error instead of a
migrate route. Both were fixed in `src/tags.rs` and `src/commands/update.rs`.

On 2026-11-30, `doctor_spec.sh` (22 cases) exposed two doctor defects: a wildcard
directory without `index.md` aborted preflight with a selector-only message instead
of the navigation error naming the directory (`src/config_tree.rs`), and workflow
diagnostics printed Rust debug values such as `String("bad")`
(`src/commands/doctor.rs`). Doctor runs once before each snapshot because its
dated drift cache and `.gitignore` entry are documented side effects.

On 2026-12-01, `adapter_state_spec.sh` (28 cases) showed that every malformed
adapter state was refused without mutation, but the diagnostic omitted the file,
so `key must be a string at line 1 column 2` gave no location. Install, update,
clear, and uninstall now prefix the native path (`src/artifacts.rs`,
`src/commands/update.rs`, `src/commands/install.rs`).

On 2026-12-02, `schema_tree_spec.sh` (15 cases) exposed two doctor contract
gaps: a missing required literal entry aborted preflight instead of being
reported as the doctor contract requires (`config_tree::resolve` now returns
absent entries for doctor while `contracts` still refuses them for tag and
update), and malformed YAML lacked the `cannot parse .cumaru/config.yaml` prefix
that update already used (`src/commands/doctor.rs`).

On 2026-12-03, closing issue 179 exposed two more defects: doctor resolved
`touched` rows from the host directory instead of the project root, so present
files were reported missing and `.cumaru/` or parent paths were not invalid
(`src/commands/doctor.rs`), and `update config` printed a malformed local config
error without naming `.cumaru/config.yaml` (`src/commands/update.rs`). Every
fix-dependent case fails on a HEAD build and passes on the working tree.

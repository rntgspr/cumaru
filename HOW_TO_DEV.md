# Developing Cumaru

This guide covers the source checkout, implementation boundaries, local build,
and verification. For installing and using the compiled CLI, start with the
[README](README.md).

## Get the source

```bash
git clone https://github.com/rntgspr/cumaru.git
cd cumaru
```

Use a stable [Rust toolchain](https://rustup.rs/) with Cargo and rustfmt. Git and cURL support source
discovery, coverage, and command checks; Bash runs the build/download scripts
and installed session hooks. The native runtime needs no Python, jq, yq, or rg.
Some retained maintenance scripts and legacy tests have separate requirements.

Before repository work, follow the startup policy in
[durable-memory/index.md](durable-memory/index.md). Load specifications on demand rather than
reading the entire memory tree.

## Repository context hooks

Codex and Claude register `SessionStart` and `UserPromptSubmit` in their
checked-in project configuration. Both use the same loader for the full
startup set and the per-prompt discipline digest.

Kimi Code CLI reads hook rules from user configuration. Generate this
checkout's two `[[hooks]]` blocks with Bash and `jq`:

```bash
bash .kimi-code/hooks/load-context.sh config
```

Add the generated entries once to `${KIMI_CODE_HOME:-$HOME/.kimi-code}/config.toml`,
keeping any existing hooks. The commands are pinned to this checkout and emit
context only within its Git root. If the checkout moves, replace those two
entries with freshly generated ones. See the
[Kimi Code hook contract](https://github.com/MoonshotAI/kimi-code/blob/main/docs/en/customization/hooks.md).

## Architecture

The CLI is native Rust. `src/main.rs` parses and dispatches commands;
`src/commands/` owns command orchestration. Shared modules hold reusable
mechanics rather than domain workflows.

| Surface | Responsibility |
|---|---|
| `walk.rs`, `paths.rs`, `markdown.rs`, `tsv.rs` | Safe traversal, Markdown inspection, and deterministic output. |
| `config.rs`, `config_tree.rs`, `tags.rs` | Embedded schemas, configured tree resolution, and balanced opaque tags. |
| `distribution.rs`, `adapter.rs`, `artifacts.rs` | Pinned remote sources, native agent surfaces, and managed publication. |
| `models.rs`, `relevance.rs` | Optional verified encoder cache and lightweight relevance fallback. |
| `domains/__base/` | Canonical kernel, universal skills, launchers, and disciplines. |
| `domains/<name>/` | Self-contained domain configuration, pillars, roles, and workflows. |
| `models/catalog.json` | Closed model metadata; model weights are downloaded separately. |

The adopter's knowledge stays in its project `.cumaru/`:

```text
.cumaru/
├── index.md
├── domain.md
├── config.yaml
├── disciplines/
├── roles/
├── templates/
└── <pillar>/
    └── index.md
```

The filesystem supplies structure and candidates. Config declares metadata/tag
requirements and explicit framework ownership. Semantic tag bodies and local-only
paths are adopter data; framework update preserves them. Domain workflows remain
agent recipes, not hardcoded CLI lifecycle commands.

Bootstrap loads kernel, domain, discipline index, and remaining disciplines before
the root candidate projection. Agents select relevant candidates, inspect headings
or summaries, and load only the necessary bodies. Context ranking aids selection;
it does not replace bootstrap, source tools, or acceptance evidence.

Read [architecture](docs/architecture.md) and the [native specification](durable-memory/specs/rust.md)
for canonical contracts. CLI package version and adopter config version are independent.

## Build and run locally

```bash
bash src/build.sh
./target/release/cumaru --version
./target/release/cumaru help
```

The script resolves its own manifest, uses `--release --locked`, and preserves
incremental artifacts. The executable is `target/release/cumaru`.
For a quick development invocation:

```bash
cargo run --manifest-path Cargo.toml -- help
```

Source-consuming commands still read GitHub main, pinned per invocation. A
local build neither refreshes installed adapter files nor makes install/update
read the local domain checkout. To test unpublished adapter and domain changes
together, use the [disposable OpenCode runtime regression](durable-memory/specs/agent-adapters.md#verification).
Runtime navigation uses the current project's `.cumaru/` or `CUMARU_ROOT`.

## Optional development PATH link

If `~/.local/bin/cumaru` is unused, create a link from the repository root:

```bash
mkdir -p ~/.local/bin
ln -s "$PWD/target/release/cumaru" ~/.local/bin/cumaru
```

Add `~/.local/bin` to PATH if needed. Rebuilding updates the executable reached by
the link; editing source alone does not. Inspect existing binaries, aliases, and
PATH precedence before changing them. This development link is separate from the
release installer's `/usr/local/bin/cumaru` destination. Do not run global upgrade
to refresh a development build.

## Verify changes

```bash
cargo fmt --manifest-path Cargo.toml --check
cargo test --manifest-path Cargo.toml --locked
bash src/build.sh
./target/release/cumaru --version
./target/release/cumaru help
git diff --check
scripts/sync-domain-kernel.sh --check
bash tests/run.sh
bash tests/run.sh --random
```

Native tests live beside implementations. The prepared-model smoke is explicitly
opt-in; its setup and limits are in the [context/model specification](durable-memory/specs/context.md).
Use disposable projects and cache roots when exercising writes. Never use a real
global installer or adopter uninstall as routine verification.

Native process regressions retain [ShellSpec 0.28.1](https://github.com/shellspec/shellspec/releases/tag/0.28.1)
as the harness and run `tests/native/` plus five reviewed legacy artifact suites.
Process tests invoke the actual release binary,
reuse legacy scenarios/fixtures, isolate HOME, and replace cURL with a closed
main-SHA source stub. `CUMARU_TEST_BINARY` optionally selects another absolute
executable path; missing binaries fail with a build instruction. `--ci` emits TAP;
`--random` reorders the same selected suite.
The [coverage inventory](tests/native/README.md) records adapted and deferred cases.

After editing canonical universal domain artifacts, follow the
[synchronization contract](durable-memory/specs/sync-domain-kernel.md). Domain-owned
exceptions must remain intact.

## Distribution and legacy boundaries

`src/install.sh` downloads a platform binary, verifies its reported version,
publishes `/usr/local/bin/cumaru`, and records `~/.config/cumaru.json`. It does not
compile source. Release assets must be published before this route can work;
local builds and routine test CI do not publish them. The
[release workflow](.github/workflows/release.yml) runs on plain numeric tag pushes.
It checks that the tag matches `Cargo.toml`, tests/builds all five assets,
smokes each executable, and publishes the complete asset set plus `SHA256SUMS`
only after every target succeeds. Linux binaries must have no ELF interpreter.
The workflow can also rebuild an existing tag through `workflow_dispatch`.
Linux ARM64 ships two assets. `cumaru-aarch64-unknown-linux-musl` is the
ARMv8.0 baseline, built without `+fp16`; the locked GEMM FP16 kernels sit behind
runtime CPU detection. `cumaru-aarch64-unknown-linux-musl-fp16` is built with
`+fp16` for CPUs that report `fphp` and `asimdhp`. The release job runs
[`scripts/check-arm64-baseline.sh`](scripts/check-arm64-baseline.sh) on the
baseline: it executes under qemu emulating a Cortex-A53 without FP16, after
proving that emulation traps an FP16 instruction. That is a simulation, not
real-hardware evidence. Releases up to 0.15.6 shipped only the FP16 build.

Supported installer targets are macOS ARM64/x86_64 and Linux ARM64/x86_64 musl.
Main pushes and pull requests only lint (domain mirrors, formatting, shell syntax);
run `cargo test --locked` and `bash tests/run.sh` locally before pushing a release tag.
The release workflow runs unit tests on Ubuntu x86_64, then builds every target, reruns the process regressions against the
built Linux asset, and publishes only when they pass. Actual build/runtime evidence for each
target remains separate from an installer's platform selection table.

The root Bash CLI and former `cuma` name are retired. Deprecated `src/*.sh` and
unported ShellSpec scenarios remain reference material; the old suite cannot run
unchanged without its removed entry point. Selected regressions now run through
`tests/run.sh` against Rust. The Bash download installer and session hooks
remain valid native distribution components. Do not use the old hosted installer
for the supported Rust executable.

Model packages in `~/.cumaru/<name>/` are distinct from the retired global source
snapshot. Existing legacy state and unrelated PATH entries are not cleaned up
automatically by the native installer.

- [Native CLI guide](docs/rust.md)
- [Testing contract](durable-memory/specs/testing.md)
- [Context and model experiments](durable-memory/plans/context/index.md)

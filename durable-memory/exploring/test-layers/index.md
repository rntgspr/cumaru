---
summary: Map every Cumaru test layer to where it runs after the lint-only push CI, list the gaps, and decide what moves out of deterministic CI.
---

# Test layers

Opened 2026-12-09, after push CI became lint-only (`33250c0`). The deterministic
suite's scope is canonical in the [testing spec](../../specs/testing.md#test-scope-audit);
this exploration only tracks placement and gaps.

## Layers and where they run

| Layer | Size | Determinism | Push/PR | Release tag | Local before tag |
|---|---|---|---|---|---|
| Lint: domain mirrors, `cargo fmt --check`, `bash -n` | 3 checks | Deterministic | Yes | No | Optional |
| Rust units (`cargo test`) | 123 tests, 25 files | Deterministic | No | `unit` job, Ubuntu x86_64, gates build | Yes |
| Native process specs (`tests/native/`) | 27 files, 150 examples | Deterministic, offline (cURL stub) | No | `regressions` job on the built Linux x86_64 asset, gates publish | Yes (`tests/run.sh`) |
| Selected legacy contracts (`tests/spec/contracts/`) | 8 suites | Deterministic, structure plus policy text | No | Same `regressions` job | Yes |
| Release smoke (`--version`, `help`, no ELF interpreter, ARM64 baseline QEMU) | 5 targets | Deterministic | No | `build` job | No |
| Encoder inference smoke (`cached_encoder_smoke`) | 1 test, `bge-micro-v2` only | Deterministic given pinned weights | No | No (`#[ignore]`) | Manual, needs `CUMARU_TEST_MODEL_ASSETS` |
| Encoder benchmark ([`bench.sh`](../encoder-catalog/bench.sh)) | 11 models, 22 queries | Ranking quality, judged | No | No | Manual |
| LLM comprehension bench (`tests/llms/`) | 11 scenarios | Pass rates over repeats | No | No | Manual, user-run only |
| Manual bench | Real project reinstall | Human-judged | No | No | Per [testing spec](../../specs/testing.md#manual-bench) |

`tests/run.sh` selects `tests/native` plus the eight legacy contract suites; CI
mode emits TAP, `--random` reorders the same selection.

## Known gaps

1. `models/catalog.json` on `main` is live for `model list`/`pull` at once; no
   check compares artifact sizes or SHA-256 with Hugging Face, and lint does not
   parse the catalog.
2. Real encoder inference never runs in CI; the only smoke is manual and covers
   one of eleven encoders.
3. Only the Linux x86_64 asset runs the process specs; macOS x86_64, Linux ARM64,
   and FP16 assets get the smoke only. macOS ARM64 is covered by the local gate.
4. A failed release burns its version (0.15.9 shipped a stale `Cargo.lock`).
5. Pull requests from other contributors only lint.

## Query-phrase tests

Decision 2026-12-09: tests whose value depends on `cumaru context "<phrase>"`
relevance belong outside deterministic CI, with the benches. Current inventory:

| Test | What it asserts | Depends on ranking |
|---|---|---|
| `tests/native/context_modes_spec.sh` (5 cases) | Silent agent mode, `--cli` stderr, invalid-config status, uncovered Markdown notice | No |
| `tests/native/model_spec.sh` release case | Lightweight fallback after release, artifacts untouched, no download | No (one-file project) |
| `src/commands/context.rs` units with `Some("egg recipes")` | Partial failures, symlink skipping, blank-query error, TSV shape | No |
| `src/relevance.rs` score asserts (lines 239, 255-256) | Exact lightweight score, long-text floor, empty document | Yes, deterministic math; line 239 pins exact weights |

## Open questions

- Should the contract tests above use a fixed non-query path (for example
  `--warm`) so no CI test passes a phrase at all?
- Should `relevance.rs` line 239 become an ordering or range assertion so scorer
  tuning does not break CI?
- Should lint validate the catalog (structure, unique names, SHA-256 format) and
  a network step verify it against Hugging Face when it changes?
- Should `cached_encoder_smoke` iterate every cached model and join a scripted
  local pre-release gate?

## Exits

- Promote: a plan that moves phrase-dependent assertions out of CI, adds catalog
  validation, and scripts the local pre-release gate.
- Drop: accept the gaps as recorded.

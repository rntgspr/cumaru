---
status: implemented
summary: Ship ten more bert-mean-v1 encoders as opt-in context backends, selected per machine, with the lightweight scorer kept as the default.
---

# Encoder catalog plan

Promotes the [encoder catalog exploration](../exploring/encoder-catalog/index.md).
Canonical contracts: [context and models](../specs/context.md) invariants 2-3 and
the [models guide](../../docs/model.md#selection).

## Acceptance criteria

1. `models/catalog.json` lists `bge-micro-v2` plus the ten `bert-mean-v1` fits,
   each pinned to a Hugging Face revision with per-artifact size and SHA-256.
2. `cumaru model pull NAME` verifies the package and writes `"model": NAME` to
   `~/.config/cumaru.json`, keeping every other key; `model release` and
   `context` follow that selection, defaulting to `bge-micro-v2` when the key is absent.
3. Without a pulled encoder, `context` keeps the lightweight scorer; nothing
   downloads automatically and the default backend does not change.
4. `model list`/`pull` ignore remote catalog rows the binary does not support,
   so later catalog growth does not break this binary.
5. The installer and `cumaru upgrade` keep the `model` key.
6. A repeatable benchmark measures every encoder on a copy of one adopter
   without touching the real model cache or selection.

## Decisions

- Selection lives in the machine-global `~/.config/cumaru.json`, not in project
  config: no schema change, one choice per machine.
- The config path is derived from the model cache root (both under `HOME`), so
  `local`, `release`, and `install` keep their signatures and tests stay isolated.
- An unknown or malformed selection fails instead of falling back silently.
- Binaries up to 0.15.7 still reject the grown remote catalog; accepted until
  the next release.
- Ranking work on the lightweight scorer is planned separately; encoders stay opt-in.

## Status

1. Done (`34843ce`): catalog, selection, tolerant catalog parsing, installer
   preservation, docs and specs.
2. Done: [`bench.sh`](../exploring/encoder-catalog/bench.sh) and
   [`queries.tsv`](../exploring/encoder-catalog/queries.tsv); 2026-12-09 results
   are in the exploration.
3. Pending: release tag and version bump.

## Verification

- `cargo test --locked -- --test-threads=1`: 121 passed, 1 ignored (manual smoke).
- `tests/native/installer_spec.sh`: 12 examples, 0 failures, including model-key preservation.
- Release-binary smoke with a scratch HOME: all ten new encoders load and rank;
  release falls back to lightweight; an unknown selection fails; live `model list`
  shows all eleven after publication.

---
summary: All eleven bert-mean-v1 encoders ship and are selectable; a 2026-12-09 22-query benchmark puts mxbai-embed-xsmall-v1, all-minilm-l6-v2, and ivysaur ahead of bge-micro-v2 at about 2x warm time; the lightweight scorer stays the default.
---

# Encoder catalog

Opened 2026-12-04. The closed catalog ([`models/catalog.json`](../../../models/catalog.json))
ships one encoder, `bge-micro-v2`, under the only implemented profile,
`bert-mean-v1`. Catalog rules live in [Context and models](../../specs/context.md)
invariant 3.

These are embedding encoders that rank `cumaru context` chunks, not generative LLMs.

## Binary constraints

From [`src/models.rs`](../../../src/models.rs):

- `bert-mean-v1` loads candle `BertModel` from `model.safetensors`, `tokenizer.json`,
  and `config.json`, then mean-pools with zero segment IDs and no query prefix.
- Every package file must stay at or below 100 MiB.
- The catalog is embedded in the binary. `parse_catalog` rejects the whole remote
  catalog when any entry is unknown to the running binary, so adding an entry on
  `main` breaks `model list` and `model pull` for older binaries until they upgrade.

## Verified fits for bert-mean-v1

Swept 2026-12-04: about 4,300 unique models from the Hugging Face
`sentence-similarity` and `feature-extraction` listings (top 1,000 by downloads,
likes, and trending each), filtered to `BertModel`, weights within 100 MiB,
`tokenizer.json`, `Transformer` + mean `Pooling` modules only (optional
`Normalize`), no required prompt, and a permissive license tag.

Every fit shares the shipped encoder's 384 dimensions and English uncased
30,522-token vocabulary, so the differences are depth, window, size, and training.

| Model | License | Weights | Layers | Window | Difference from bge-micro-v2 |
|---|---|---|---|---|---|
| `TaylorAI/bge-micro-v2` (shipped) | MIT | 34.8 MB | 3 | 512 | Baseline; fp32 |
| `Mihaiii/Venusaur` | MIT | 62.5 MB | 2 | 512 | Fewer layers, so faster; distilled from bge-micro lineage |
| `Mihaiii/Bulbasaur` | MIT | 69.6 MB | 3 | 512 | Same depth, retrained; larger file |
| `sentence-transformers/paraphrase-MiniLM-L3-v2` | Apache-2.0 | 69.6 MB | 3 | 128 | Same depth, paraphrase-tuned, short window |
| `mixedbread-ai/mxbai-embed-xsmall-v1` | Apache-2.0 | 48.2 MB | 6 | 4,096 positions | 2x depth, fp16, long window, retrieval-tuned, 2024 |
| `sentence-transformers/all-MiniLM-L6-v2` | Apache-2.0 | 90.9 MB | 6 | 256 | 2x depth, general-purpose de facto standard |
| `sentence-transformers/msmarco-MiniLM-L6-v3` | Apache-2.0 | 90.9 MB | 6 | 512 | 2x depth, query-to-passage retrieval (MS MARCO) |
| `avsolatorio/GIST-all-MiniLM-L6-v2` | MIT | 90.9 MB | 6 | 512 | MiniLM-L6 fine-tuned with guided negatives |
| `Mihaiii/Ivysaur` | MIT | 90.9 MB | 6 | 512 | 2x depth, same author line as Venusaur |
| `sentence-transformers/paraphrase-MiniLM-L6-v2` | Apache-2.0 | 90.9 MB | 6 | 128 | 2x depth, paraphrase-tuned, short window |
| `thenlper/gte-small` | MIT | 66.7 MB | 12 | 512 | 4x depth, fp16, strongest quality in budget |

Window is `sentence_bert_config.json` `max_seq_length` (positions when absent); a
catalog entry's `max_tokens` must not exceed it. Latency scales roughly with
layers; see the measured warm cost below.

Excluded although mean-pooled BERT within budget:

- Extra `Dense` projection after pooling: `MongoDB/mdbr-leaf-ir`, `MongoDB/mdbr-leaf-mt`.
- Required query prompt: `mdbr-leaf-*`, `Snowflake/snowflake-arctic-embed-xs` (also CLS).
- No license tag: `TaylorAI/gte-tiny`, `sentence-transformers/multi-qa-MiniLM-L6-cos-v1`.
- Semantic-cache tuned, 128 window: `redis/langcache-embed-v3-small`.
- Language-specific: `cointegrated/rubert-tiny2`, `BAAI/bge-small-zh-v1.5`, others.

## Rejected by the budget

Mean-pooled BERT, but weights exceed 100 MiB:

- `sentence-transformers/all-MiniLM-L12-v2` and `intfloat/e5-small-v2`: 133.5 MB.
- `intfloat/multilingual-e5-small` and
  `sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2`: 470.6 MB. The only
  multilingual mean-pooled BERT options found.

## Needing a new profile

- CLS pooling: `BAAI/bge-small-en-v1.5`, `Snowflake/snowflake-arctic-embed-xs`.
- Other architectures: `ibm-granite/granite-embedding-30m-english` (RoBERTa),
  `ibm-granite/granite-embedding-small-english-r2` (ModernBERT),
  `ibm-granite/granite-embedding-107m-multilingual` (XLM-RoBERTa),
  `google/embeddinggemma-300m` and `tardellirs/colibri-embed-ptbr` (Gemma 3,
  Gemma license).
- Static embeddings: `minishlab/potion-base-8M` (MIT, 30.2 MB, `model2vec`) has no
  transformer pass, so it would be the fastest option, but needs a lookup-and-average
  profile instead of candle `BertModel`.

## Benchmark shortlist

One candidate per trade-off, each against `bge-micro-v2` on this repository's
context queries, measuring ranking quality and warm-cache time:

- Speed: `Mihaiii/Venusaur` (2 layers, the only fit faster than the baseline).
- Balance: `mixedbread-ai/mxbai-embed-xsmall-v1` (6 layers, retrieval-tuned, 48.2 MB).
- Quality ceiling: `thenlper/gte-small` (12 layers, 66.7 MB).

## Measured warm cost

2026-12-04, scratch build with all four entries in the embedded catalog and the
encoder chosen by an environment override, on a copy of the cumaru.dev adopter
(1,087 source chunks from 74 files), Apple Silicon CPU, `cumaru context --warm`:

| Model | Source scope warm | Relative |
|---|---|---|
| `bge-micro-v2` | 24.4 s | 1.0x |
| `Mihaiii/Venusaur` | 15.6 s | 0.64x |
| `mixedbread-ai/mxbai-embed-xsmall-v1` | 47.8 s | 1.96x |
| `thenlper/gte-small` | 95.0 s | 3.89x |

All four load through candle `BertModel` with `DType::F32`, including the fp16
weights of `mxbai-embed-xsmall-v1` and `gte-small`.

## Judged ranking quality

2026-12-07, ten English queries over cumaru.dev written by a project agent, each
with expected files; 1 when an expected file ranks first, 0.5 within the top 5:

| Model | Score /10 | Top-1 margin |
|---|---|---|
| `bge-micro-v2` | 9.5 | moderate |
| `thenlper/gte-small` | 9.5 | narrowest (about 0.1-0.5) |
| `Mihaiii/Venusaur` | 9.0 | ties and near-ties on plan indexes |
| `mixedbread-ai/mxbai-embed-xsmall-v1` | 9.0 | widest (for example 6.86 vs 4.69) |

The hardest query (deploy and production branch, expected `domain.md`) ranked
first only under `mxbai-embed-xsmall-v1`, by 3.96 vs 3.74. With n=10 and
author-biased vocabulary, every gap is within noise: no candidate beats the
shipped encoder, and `gte-small` pays 3.9x warm time for parity.

## Full catalog benchmark

2026-12-09, `bench.sh` on a copy of cumaru.dev (`meta.context` framework, adopter,
and `src` source scopes), 22 queries from [`queries.tsv`](queries.tsv), cumaru
0.15.7 local build, Apple Silicon CPU. Warm is cold `context --reset --warm`;
query is the total for all 22 queries; margin is the mean top-1 minus top-2 score.

| Model | Warm s | Query s | Score /22 | Top-1 | Top-5 | Margin |
|---|---|---|---|---|---|---|
| `mxbai-embed-xsmall-v1` | 64.1 | 7.0 | 18.0 | 16 | 20 | 0.69 |
| `all-minilm-l6-v2` | 62.4 | 9.5 | 18.0 | 15 | 21 | 0.70 |
| `ivysaur` | 64.4 | 9.6 | 18.0 | 15 | 21 | 0.24 |
| `gist-all-minilm-l6-v2` | 68.1 | 9.9 | 17.5 | 15 | 20 | 0.23 |
| `bge-micro-v2` (default) | 33.1 | 6.0 | 16.5 | 14 | 19 | 0.44 |
| `paraphrase-minilm-l3-v2` | 31.4 | 8.1 | 16.0 | 14 | 18 | 0.61 |
| `gte-small` | 133.4 | 8.7 | 15.5 | 14 | 17 | 0.15 |
| `bulbasaur` | 31.4 | 8.0 | 13.5 | 11 | 16 | 0.18 |
| `venusaur` | 21.1 | 7.5 | 13.0 | 11 | 15 | 0.44 |
| `msmarco-minilm-l6-v3` | 63.5 | 10.4 | 13.0 | 11 | 15 | 0.62 |
| `paraphrase-minilm-l6-v2` | 65.1 | 9.9 | 13.0 | 10 | 16 | 0.71 |

Every model ranks seven queries first (debugging, TDD, comments, documentation
entry points, the context explainer, code block, and lead role); the spread comes
from the design-language spec, the site header, blast radius, YAGNI, and deploy. No model
finds the hand-off template within the top 10, which points at the query or the
template's placeholder text rather than the encoders.

Reading: the three 18/22 encoders gain 1.5 points (about two queries) over
`bge-micro-v2` for roughly 2x warm time; `mxbai-embed-xsmall-v1` pairs that with
the fastest 6-layer query time and the widest margin. `venusaur` is fastest but
loses 3.5 points; `gte-small` is slowest without a quality gain. One author wrote
the queries over one adopter, so the gap is suggestive, not settled.

## Rerunning the benchmark

[`bench.sh`](bench.sh) copies an adopter, then per catalog encoder measures cold
`context --reset --warm` time, total query time, and ranking over
[`queries.tsv`](queries.tsv) (query, expected-path regex; 1 point at rank 1, 0.5 in
the top 5). Models live in a separate bench HOME, so the real cache and selection
are untouched:

```bash
durable-memory/exploring/encoder-catalog/bench.sh ../cumaru.dev
```

## Open questions

- Would a larger, adopter-independent query set separate `mxbai-embed-xsmall-v1`
  margins from noise?
- Is a static `model2vec` profile worth the code for near-instant warm caches?
- Should the remote catalog tolerate unknown entries so a new model does not
  break older binaries?

## Exits

- Shipped 2026-12-09: all eleven encoders are in the catalog and selectable with
  `cumaru model pull NAME` ([Models guide](../../../docs/model.md#selection)).
- Default unchanged: without a pulled encoder, context keeps the lightweight
  scorer, which stays the planned focus; encoders remain an explicit opt-in.

## Sources

- [bge-micro-v2](https://huggingface.co/TaylorAI/bge-micro-v2)
- [mxbai-embed-xsmall-v1](https://huggingface.co/mixedbread-ai/mxbai-embed-xsmall-v1)
- [gte-small](https://huggingface.co/thenlper/gte-small)
- [paraphrase-MiniLM-L3-v2](https://huggingface.co/sentence-transformers/paraphrase-MiniLM-L3-v2)
- [all-MiniLM-L6-v2](https://huggingface.co/sentence-transformers/all-MiniLM-L6-v2)
- [Venusaur](https://huggingface.co/Mihaiii/Venusaur)
- [Bulbasaur](https://huggingface.co/Mihaiii/Bulbasaur)
- [Ivysaur](https://huggingface.co/Mihaiii/Ivysaur)
- [msmarco-MiniLM-L6-v3](https://huggingface.co/sentence-transformers/msmarco-MiniLM-L6-v3)
- [GIST-all-MiniLM-L6-v2](https://huggingface.co/avsolatorio/GIST-all-MiniLM-L6-v2)
- [mdbr-leaf-ir](https://huggingface.co/MongoDB/mdbr-leaf-ir)
- [potion-base-8M](https://huggingface.co/minishlab/potion-base-8M)
- [Hugging Face sentence-similarity models](https://huggingface.co/models?pipeline_tag=sentence-similarity)

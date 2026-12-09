# `cumaru model`

Manage optional local encoders independently of projects and query commands.

```bash
cumaru model list
cumaru model pull bge-micro-v2
cumaru model pull venusaur
cumaru model release
```

## Selection

One encoder is selected per machine, in the `model` key of
`~/.config/cumaru.json`; without the key, `bge-micro-v2` is selected. `pull`
writes the key after the package is verified, keeping every other key, so
`cumaru model pull venusaur` installs and switches to that encoder. Other
installed packages stay on disk. The installer and `cumaru upgrade` keep the
key. An unknown or malformed selection is an error. Each encoder keeps its own
vector cache identity, so switching re-embeds instead of mixing vectors, and
scores are not comparable across encoders.

| Name | Weights | Layers | `max_tokens` |
|---|---|---|---|
| `bge-micro-v2` (default) | 34.8 MB | 3 | 512 |
| `venusaur` | 62.5 MB | 2 | 512 |
| `bulbasaur` | 69.6 MB | 3 | 512 |
| `paraphrase-minilm-l3-v2` | 69.6 MB | 3 | 128 |
| `mxbai-embed-xsmall-v1` | 48.2 MB | 6 | 512 |
| `all-minilm-l6-v2` | 90.9 MB | 6 | 256 |
| `msmarco-minilm-l6-v3` | 90.9 MB | 6 | 512 |
| `gist-all-minilm-l6-v2` | 90.9 MB | 6 | 512 |
| `ivysaur` | 90.9 MB | 6 | 512 |
| `paraphrase-minilm-l6-v2` | 90.9 MB | 6 | 128 |
| `gte-small` | 66.7 MB | 12 | 512 |

All use the `bert-mean-v1` profile: candle `BertModel`, mean pooling, 384
dimensions. Repositories, revisions, and licenses are in the
[catalog](../models/catalog.json); measured trade-offs are in the
[encoder catalog exploration](../durable-memory/exploring/encoder-catalog/index.md).

`list` reads the closed `models/catalog.json` from GitHub main, pinned to one
commit, and prints names, total artifact bytes, and licenses of the entries this
binary supports; newer entries are ignored. It works outside an
adopter and writes nothing. A missing catalog or network failure is an error,
not a fallback to invented remote availability. The catalog must be published
to main before live operations can use new entries.

`pull` downloads and enables a model. It replaces the former `push` command.
Only names and exact package metadata supported by this binary are accepted;
arbitrary model IDs, URLs, and local imports are
not supported. Catalog expansion or changed metadata requires corresponding
binary support.

The command downloads pinned artifacts, verifies sizes and SHA-256, then stages
and publishes a complete package under `~/.cumaru/NAME/`:

```text
model.safetensors
tokenizer.json
config.json
manifest.json
```

`bge-micro-v2` artifacts total 35,498,070 bytes, plus the local manifest. Weights
are not embedded in the CLI. An identical installed package is reused without
downloading artifacts; a released package is re-enabled after validation. Pull
still reads the remote catalog. Existing invalid/different packages are rejected
and preserved; pull does not repair or
overwrite them. Download/verification failures create no cache state. Publication
failures may leave a newly created empty cache root; private staging is cleaned.

Cache symlinks, non-directory parents, and nonregular package files are refused.
Legacy `~/.cumaru` contents and other directories remain intact. No adopter files,
global binary, or other `~/.config/cumaru.json` keys are changed. Concurrent destination creation
is checked before rename; these checks are not filesystem locks.

## Release and reuse

`cumaru model release` takes no arguments and works offline, outside any project.
It disables the selected cached encoder so subsequent context queries use the
original lightweight scorer. Model weights, tokenizer, configuration, and manifest
remain unchanged. Repeating release or releasing without a package is a no-op;
an absent cache is never created.

The empty regular file `~/.cumaru/NAME/.released` records this state.
Context skips explicitly released packages, including damaged ones, without
loading or verifying their artifacts. Invalid markers and unsafe cache paths
remain errors. Existing packages without this marker retain their enabled state.
Run `cumaru model pull NAME` to verify and re-enable the retained package;
failed verification leaves it released. No command deletes the model package.

List and pull need cURL for public HTTPS reads. Normal queries use enabled installed
packages offline; no Python, server, GPU, or external inference shared library
is needed. `HOME` must resolve to an absolute user home path.

Exit codes: `0` success/no-op; `1` network, compatibility, integrity, safety, or
publication failure; `2` malformed CLI invocation.

- [Context queries](context.md)
- [Closed catalog](../models/catalog.json)
- [TaylorAI model and license](https://huggingface.co/TaylorAI/bge-micro-v2)

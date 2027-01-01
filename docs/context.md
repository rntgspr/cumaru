# `cumaru context`

Rank the files of three [scopes](#scopes) (`framework`, `adopter`, `source`)
against an English query. It is offline and never changes knowledge files, needs
no config or summaries, and returns paths and scores rather than generated text
or retrieved fragments. With an enabled encoder, ranking, `--warm` and `--reset`
write the [vector cache](#vector-cache) under `.cumaru/.cache/context/` and may
add an ignore rule to the project `.gitignore`; the lightweight backend writes
nothing.

```bash
cumaru context "look for egg recipes"
cumaru context --full "look for egg recipes" # every ranked file, not the best 16
cumaru context --warm          # build or refresh the vector cache only
cumaru context --reset [QUERY] # delete and rebuild the vector cache
cumaru context --scope source "vector cache" # one scope only
cumaru context "look for egg recipes" --cli   # humans only: show captured errors on stderr
```

> **Agents must not pass `--cli`.** `cumaru context` is an agent command and is
> silent by default: stderr stays empty and stdout carries only result rows.
> `--cli` is for a human at a terminal; it prints the captured errors, cache
> progress, backend notice, and the files `meta.context` leaves out on stderr.
> Exit codes are the same in both modes.

Output is headerless TSV: a path with a line range, then a score from `0.00`
to `10.00` with exactly two decimal places. Installed-tree rows use the same
[`cumaru get`](get.md) selector form that [`cumaru map`](map.md) prints:

```text
disciplines/kiss.md:9,28	6.80
./src/vectors.rs:40,62	6.31
index.md:14,41	6.12
```

`framework` and `adopter` rows are relative to the installed tree (`.cumaru/`
by default). Pass these selectors to `cumaru get` unchanged. A `source` row
starts with `./` and is relative to the project root; `get` does not accept
it. Read external source lines with normal tools (`sed -n 'START,ENDp' PATH`).
Every range is trimmed of blank edge lines, matching the `get` header.

For the installed tree, use `context` or [`cumaru tree`](tree.md) to discover,
`map` to outline a file, and `get` to read, even when the path is already
known. If `context` fails or gives weak results, try bounded `tree` discovery.
Report a gap if the CLI cannot retrieve the evidence; do not fall back to raw
reads or searches in the tree. See the [adapter guide](agent-adapters.md#opencode-v2)
for OpenCode's targeted guard.

With the encoder, the range is the innermost `map` section containing the paragraph whose chunk scored best (the paragraph itself before any heading; for a non-Markdown source file, the raw best-chunk range); with the
lightweight scorer it is the whole file (`path:1,N`), and an empty file prints
its bare path. Sort order is descending displayed score, with byte-order
selectors for ties; all scopes merge into one list, and only the best 16 rows print unless `--full` is given. A Markdown `index.md` is evaluated like every other visible
host. A QUERY is required unless `--warm` or `--reset` is given (status 2).

## Scopes

`meta.context` in `.cumaru/config.yaml` lists files or directories per scope
(schema: [`config.schema.json`](../schemas/config.schema.json); shipped
defaults: each `domains/<domain>/config.yaml`):

| Scope | Entries relative to | Indexed files |
|---|---|---|
| `framework` | `.cumaru/` | Visible `.md` files; framework-owned material such as `domain.md`, `disciplines`, `roles`, `templates`. |
| `adopter` | `.cumaru/` | Visible `.md` files; pillars that grow with adopter content such as `specs`, `plans`. |
| `source` | project root | Every visible UTF-8 text file up to 1 MiB; binary, non-UTF-8, and larger files are skipped silently. `.gitignore` is not honored. Entries may be globs (see below). |

Source-code search with Cumaru is optional. Project files outside the installed
knowledge tree are not indexed or cached by default. To include them, explicitly
select project-relative paths or globs under `meta.context.source`. Opting in
only changes `context` ranking and cache inputs; those files remain readable and
searchable with normal tools and do not come under the adapter's read guard.

A literal `source` directory is indexed recursively. A `source` entry may also
be a gitignore-style glob to filter by name or extension: `*` and `?` stay
within one path segment and `**/` spans zero or more directories, so
`app/src/**/*.ts` selects every `.ts` file under `app/src` at any depth. The
glob walks from its literal prefix (`app/src`); a missing prefix is skipped
like a missing path, and a glob that matches no file is silent.

A `.cumaru/` file covered by both lists belongs to the longest (most specific)
entry; one covered by neither is not indexed. With `--cli`, the command names
every visible `.cumaru/` Markdown file left out this way, so a partial search is
not mistaken for a complete one. The base domain ships `adopter: []`, so adopter
content in a base install is not ranked by default; list the adopter's own
directories in `meta.context.adopter` to include them. Absolute paths, `..` segments, and
(`framework`/`adopter`) symlinked entries are configuration errors. A listed path
that does not exist is skipped silently and does not change the exit status;
`cumaru doctor` reports it under [Context paths](doctor.md#the-11-checks). Without a config, an unreadable one, or no `meta.context`, every visible
`.cumaru/` Markdown file is ranked as `adopter`.

`--scope framework|adopter|source` restricts ranking, `--warm`, and `--reset` to
one scope; without it all three are used.

## Backend selection

- Enabled, valid `~/.cumaru/NAME/` for the encoder selected in `~/.config/cumaru.json`
  (`bge-micro-v2` when unset; see [selection](model.md#selection)): verify the local
  manifest, sizes, and checksums, then load the encoder with Candle on CPU.
- No supported package or an explicitly released package: use the original compact lexical/numerical scorer.
- Present invalid, damaged, or incompatible enabled package, unsafe cache paths,
  or an invalid release marker: fail explicitly;
  never silently switch to fallback.

The selected backend (encoder name or `lightweight`) is reported on stderr. `context` downloads nothing. Install an optional encoder explicitly with
[`cumaru model pull`](model.md). `cumaru model release` restores lightweight ranking
without deleting cached files; pull verifies and re-enables them. Other commands
do not initialize inference.

## Vector cache

With the encoder enabled, vectors are cached per chunk in one directory per scope,
`.cumaru/.cache/context/<scope>/<model>@<revision>.v<format>.json`; scopes never
prune each other, and files of the old single-cache layout directly in
`.cumaru/.cache/context/` are removed on the first save. Each chunk is keyed
by the SHA-256 of the exact token IDs fed to the model, so unchanged paragraphs
are reused across edits, renames, and documents, edited paragraphs are
re-embedded, and chunks no longer present are pruned. A chunking or tokenizer
change produces new keys on its own; a model or format change uses a new file,
and files for other models or formats are removed on save. A missing,
unreadable, or mismatched cache is rebuilt silently; a failed save only warns
on stderr. Rankings are identical with or without the cache. Hidden paths are
never ranked, so the cache never appears in results.

Building is reported on stderr, so stdout stays pure TSV: a start notice, one
line per file that needed new embeddings, and a summary. On a terminal the
per-file line is rewritten in place.

```text
cumaru context: building vector cache in .cumaru/.cache/context/framework/
cumaru context: [  1/119] disciplines/acceptance-testing.md (+8 chunks)
cumaru context: .cumaru/.cache/context/framework/: cached 992 chunks (992 new from 119 files) in 22.1s
```

`--warm` builds without ranking and reports `vector cache is up to date` when
nothing changed; without an enabled encoder it reports that there is nothing to
cache and exits 0. `--reset` deletes `.cumaru/.cache/context/` first, or only
`.cumaru/.cache/context/<scope>/` with `--scope`, also when no encoder is
enabled.
`cumaru update --apply` warms every scope's cache after a successful publication or an
up-to-date check, warning instead of failing. `cumaru doctor` warms only the
`adopter` scope, after a passing report and only with `meta.doctor.after.warm: true`,
and fails on a warm error ([doctor](doctor.md)).

When it writes the cache, `context` appends this entry to the project
`.gitignore`, creating the file if needed, unless a line already names
`.cumaru/.cache/`, active or commented out. Comment the line to version the
cache:

```text
# Cumaru local cache (context vectors); comment out the next line to version it.
.cumaru/.cache/
```

On a 119-document, ~300 KB tree (991 unique chunks, 4.5 MB cache), the first
encoder run took ~22 s, later runs ~0.22 s, and a one-paragraph edit ~0.24 s.

The fallback uses experimental coefficients trained on disclosed synthetic examples;
it does not understand arbitrary paraphrases. The encoder uses normalized mean-pooled
vectors and `10 * clamp(cosine, 0, 1)`. Both scales are experimental, not probabilities
or calibrated absolute relevance. Scores across backends are not interchangeable.
Current encoder observations give nonzero scores to irrelevant documents; compare
ordering and inspect results rather than assuming an acceptance threshold.

## Limits and failures

Queries are limited to 1,024 UTF-8 bytes and must contain searchable terms.
Each host is limited to 1 MiB; over-budget hosts are diagnosed, not truncated.
The fallback covers paragraphs with overlapping 128-word windows. The encoder
covers paragraphs with 510-token windows plus BERT specials and 32-token overlap.
Each file retains its highest fragment score. Query embeddings cannot exceed
the model's 512-token limit. No persistent document/vector index is implemented.

Code, headings, and links remain textual signals. Links are not followed. Hidden
descendants are pruned; a symlinked `.cumaru/` root and unsafe traversal paths are
rejected, while symlinked files and directories found while walking are skipped
silently, never followed.
Individual UTF-8, read, budget, or traversal failures still let safe rows emit,
with status 1. Invalid queries, roots, configs, or cached models fail before
ranking output with no rows. An invalid `config.yaml` (including a pre-v9 config)
is such a failure, not a config-free fallback. Failures are reported on stderr
only with `--cli`; by default they are silent and only the status shows them.
Empty visible inventories succeed with no rows. `--reset` removes the selected
scope cache (or the whole context cache without `--scope`) even when no encoder
is enabled.

Exit codes: `0` complete ranking; `1` validation/runtime/partial-result failure;
`2` malformed invocation. No project, model, adapter, or Git state is modified.

- [Model management](model.md)
- [Scorer experiments](../durable-memory/plans/context/lightweight/README.md)
- [Model/no-model comparison](../durable-memory/plans/context/comparison.md)

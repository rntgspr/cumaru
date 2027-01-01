---
name: opencode-cumaru-cli-only-reads
description: Route agent reads and searches of the installed knowledge tree through the Cumaru CLI
summary: Route adopter knowledge reads through the CLI and verify OpenCode refresh, targeted vetoes, and spontaneous model retrieval separately.
status: open
priority: medium
---

# Issue 188: Enforce CLI-only knowledge reads in OpenCode V2

This issue applies to projects that install the OpenCode adapter, not to the
Cumaru source checkout. The existing smoke confirmed context delivery and a
shell veto, but the 0.19.0 guard only redirects recognized shell reads
(`cat`, `head`, `tail`, and non-in-place `sed` targeting Markdown). Shell `rg`
and native `read`, `grep`, and `glob` are not covered by that redirect. The
reported trace searched `src/`, so it does not demonstrate a tree read.

## Risk

- In 0.19.0, the discipline allowed direct reads of known files and the search
  skill allowed raw `rg` as a fallback. Agents could follow those instructions
  and still violate the intended CLI-only rule.

## Required invariant

In an adopter, the agent discovers and retrieves content in `.cumaru/` (or the
installed `CUMARU_ROOT`) through the Cumaru CLI, even when it knows the path.
A direct tool attempt covered by the guard must be denied before it returns
content, with guidance to use the CLI. Keep normal CLI calls and
adapter-managed bootstrap delivery working. The guard is not an OS filesystem
sandbox.

Source files outside the installed tree, such as `src/`, remain readable and
searchable with ordinary tools. Using Cumaru for source search is optional.
Do not add source files to the context cache automatically: the adopter must
explicitly select them through [`meta.context.source`](../../docs/context.md#scopes).
Opting in to indexing does not bring those files under the read guard.

## Work

1. Align `cumaru-first`, `cumaru-search`, and their documented contracts with
   CLI-only access. Use `context` or `tree` for discovery, `map` for sections,
   and `get` for content; do not fall back to raw reads or searches in the tree.
2. On a disposable adopter, inspect OpenCode V2 permission events for native
   reads and searches (`read`, `grep`, `glob`) and shell reads and searches
   (including `rg`). Extend the existing project-local guard where the API
   exposes enough information to identify the tree. Record any uncovered paths
   rather than claiming full enforcement.
3. Preserve adopter-owned JSONC, permissions, and shared skills. Leave the
   Cumaru source checkout and global OpenCode config unchanged. New tool
   registrations, MCP, and LSP are out of scope.

## Tests

- With a local mock provider, assert that targeted native and shell calls
  return a denial with CLI guidance and no knowledge content, while the
  session can continue with `cumaru map` and `cumaru get`. Test the default
  and renamed roots, plus normal reads and searches in `src/`.
- Verify separately that the installed discipline and digest reach the model
  request. In a fresh adopter session, ask a question whose answer is in the
  knowledge tree without mentioning Cumaru or giving the path. Check the trace
  for CLI retrieval; do not use model compliance as proof of enforcement.

## Disposable smoke results

OpenCode 2.6.4 and Cumaru 0.19.0, with a local scripted provider and isolated
home/config. The released adapter denied `cat` with CLI guidance, but native
`read` and `grep` and shell `rg` returned the fixture content. Native `glob`
returned its path.

A throwaway `permission.evaluate` extension denied all four targeted calls
with `permission.rejected`, CLI guidance, and no fixture content or path in
those results. This passed for `.cumaru/` and `.knowledge/`. `read` supplies a
project-relative resource; `grep` and `glob` supply the search path in
`metadata.path`, not in `resources`. Shell `rg` supplied command text. Native
source reads and searches, shell `rg` in `src/`, and `cumaru map` and `cumaru get`
all passed. Each run received both full hook payloads once, in order, on all
12 conversation requests.

This proves targeted vetoes without adding a tool or changing the delivered
adapter. Broad searches, other shell forms, and live model adherence were not
validated by this smoke.

## Installed adapter verification

The opt-in [runtime regression](../../tests/opencode-runtime.test.mjs) installs
this adapter from the working tree into disposable projects and runs OpenCode
2.6.4 against a loopback scripted provider. It passed for `.cumaru/` and
`.knowledge/`: native `read`, `grep`, `glob`, and simple shell `rg` returned
`permission.rejected` with CLI guidance and no fixture path or contents;
the existing `cat` redirect still denied with CLI guidance. Normal source
access, `cumaru map`, and `cumaru get` succeeded after the denials. The source
fixture was ranked only after explicit opt-in and remained available through
ordinary tools. Both complete hook
payloads reached all 12 conversation requests exactly once and in order for
each root. The runtime check exposed corrupted UTF-8 at a subprocess chunk
boundary; the plugin now collects bytes before decoding.

The guard is scoped to explicit targets; it does not interpret arbitrary
shell commands, resolve symlinks, or filter broad search results. A scripted
provider proves delivery and veto behavior, not spontaneous model adherence.

## Live model bench

The `search-*` scenarios ask for evidence without naming Cumaru or supplying
file paths. Synthetic traces validated all six rubrics. The live attempt used
OpenCode 2.6.4, `nine-router/nine-router-coder`, one run per scenario, and a
100-second limit. Local traces are under `tests/llms/results/20270101T074355Z/`.

`search-tree-structure` passed: the model read the specs index, discovered
all four areas with `cumaru tree specs`, and consulted their indexes using
`cumaru get` before answering. The four additional subtree listings were
unnecessary for the overview but stayed within the CLI.

The runner marked the other five runs `error`. In `search-context-translated`,
the model selected `cumaru-search`, issued an English `cumaru context` query,
used bounded `cumaru tree` discovery, and retrieved the five-minute interval
with `cumaru get specs/notifications/index.md` before answering. Its `rg --files`
call explicitly excluded `.cumaru/`. That run satisfied all automated checks,
but the runner did not retain the adapter exit code to distinguish a timeout
from another failure. The other four runs ended before retrieving the required
evidence. No raw read or search targeting `.cumaru/` was observed in the six
traces, including denied attempts.

`--standalone` starts a private server but still loads global instructions
and skills. The model also loaded `graphify` and one shell call sourced a
workspace environment file. This is not an adopter-only baseline. Keep the
live adherence check open and repeat with filesystem and credential isolation.

## Refreshing an existing adopter

`cumaru update agent opencode` previews the complete managed integration.
`--apply` restores the plugin, fallback, skills, launchers, and owned JSONC
entries together. To refresh the installed kernel and discipline prose in the
same operation, add `--prose`. Without a prose selector, agent refresh leaves
those knowledge files alone. No checkout or global OpenCode config is edited.

The [adopter regression](../../tests/native/opencode_adapter_spec.sh) restores
five stale artifacts in one apply for both `.cumaru/` and `.knowledge/`, with
an unchanged preview, exact restored bytes, and preserved `0600` modes on the
plugin and JSONC. It also checks unrelated settings, shared skills, and an
unselected opt-in. The [lifecycle cases](../../tests/native/lifecycle_spec.sh)
cover repeated opt-ins with prose, refusal before writes for an unknown
selection, retired syntax, and clear with no drift cache.

## Adopter observation: cumaru.dev

Before refresh, the local executable reported `0.19.1`, but the project had
no OpenCode plugin, fallback, or native role skill. An OpenCode 2.6.4 session
returned installed Markdown through both direct `read` calls and a shell
loop using `cat`. The shared role skill still prescribed direct reads, but the
trace does not identify it as the source of the loop. The loop also falls
outside the lexical guard. This was not a failure of an installed plugin.

After the maintainer refreshed the integration, the plugin, fallback, and
native role skill were present alongside the shared copy. The maintainer
confirmed the role worked. The trace shows successful `cumaru get` calls,
including `roles/lead.md`, and no direct `read` calls into the tree. It also
shows a filesystem glob used to enumerate disciplines before a batched `get`
failed with status `1` at the 32,768-byte output limit; smaller calls recovered
through the CLI. This was not a clean CLI-only discovery trace, a targeted
veto test, or a spontaneous retrieval test. The exact role skill copy and
whether the plugin resolved the same binary on the server's `PATH` were not
confirmed.

## Local regression checks

Local `0.19.1` verification passed 131 Rust tests (one ignored), seven plugin
unit tests, both opt-in OpenCode runtime smokes, and all 387 examples in
`bash tests/run.sh --ci`. The focused ShellSpec rerun also passed all 49
OpenCode, lifecycle, and edge examples. Formatting, shell syntax, universal
mirror synchronization, and diff checks passed.

## References

- [Current adapter contract](../specs/agent-adapters.md#opencode-v2)
- [Current skill contract](../specs/skill-cli-contracts.md#review-coverage)
- [OpenCode V2 permission hooks](https://opencode.ai/docs/build/plugins/server#permissions-1)

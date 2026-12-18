---
summary: Active implementation plans for context relevance ranking and independent optional model management.
---

# Plans

- [Context](context/index.md): local Markdown ranking, optional cached encoders, and model management.
- [Encoder catalog](encoder-catalog.md): ten more opt-in `bert-mean-v1` encoders, machine-global selection, and benchmark.
- [Feedback](feedback.md): agent-sent `cumaru feedback` with client and server size and rate limits, stored in expiring Redis keys.
- [Hooks](hooks.md): native `cumaru hooks` payloads and per-prompt discipline digest.
- [Vault-memory disambiguation](vault-memory-disambiguation.md): search-before-write, term aliases, conflict status, authority, validity, and bulk ingest.

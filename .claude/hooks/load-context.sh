#!/usr/bin/env bash
# Claude entry point for the repository context loader; the canonical script is shared with Codex.
exec /bin/bash "$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.codex/hooks" && pwd)/load-context.sh" "$@"

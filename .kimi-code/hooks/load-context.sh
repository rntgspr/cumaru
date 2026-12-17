#!/usr/bin/env bash
# Adapts the shared repository context loader to Kimi Code hooks.
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
checkout=$(cd -- "$script_dir/../.." && pwd -P)
mode=${1:-session}

if [[ "$mode" == config ]]; then
  jq -nr --arg script "$script_dir/load-context.sh" '
    [["SessionStart", "session"], ["UserPromptSubmit", "prompt"]][]
    | . as [$event, $mode]
    | "[[hooks]]\nevent = \($event | @json)\ncommand = \(["/bin/bash", $script, $mode] | @sh | @json)\n"
  '
  exit
fi

session_root=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
session_root=$(cd -- "$session_root" && pwd -P) || exit 0
[[ "$session_root" == "$checkout" ]] || exit 0

/bin/bash "$checkout/.agents/scripts/load-context.sh" "$mode" |
  jq -Rs '{hookSpecificOutput: {additionalContext: .}}'

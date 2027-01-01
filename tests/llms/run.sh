#!/usr/bin/env bash
set -euo pipefail

# Opt-in LLM comprehension bench: installs the local checkout into scratch projects,
# runs each scenario headless per adapter, and records transcripts plus pass rates.
# Never selected by tests/run.sh or CI. See tests/llms/README.md.

BENCH_DIR=$(cd "$(dirname "$0")" && pwd)
REPO_DIR=$(cd "$BENCH_DIR/../.." && pwd)

usage() {
  cat >&2 <<'EOF'
Usage: bash tests/llms/run.sh [--scenario ID]... [--adapter claude|codex|opencode]...
                              [--repeat N] [--model NAME] [--timeout SECONDS] [--keep]
EOF
  exit 2
}

scenarios=()
adapters=()
repeat_override=""
model=""
run_timeout=300
keep=0
while [ $# -gt 0 ]; do
  case "$1" in
    --scenario) [ $# -ge 2 ] || usage; scenarios+=("$2"); shift 2 ;;
    --adapter) [ $# -ge 2 ] || usage; adapters+=("$2"); shift 2 ;;
    --repeat) [ $# -ge 2 ] || usage; repeat_override=$2; shift 2 ;;
    --model) [ $# -ge 2 ] || usage; model=$2; shift 2 ;;
    --timeout) [ $# -ge 2 ] || usage; run_timeout=$2; shift 2 ;;
    --keep) keep=1; shift ;;
    -h|--help) usage ;;
    *) printf 'Unknown argument: %s\n' "$1" >&2; usage ;;
  esac
done

for tool in cumaru jq yq git timeout; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'The LLM bench requires %s in PATH.\n' "$tool" >&2
    exit 2
  fi
done

if [ ${#scenarios[@]} -eq 0 ]; then
  for file in "$BENCH_DIR"/scenarios/*.md; do
    scenarios+=("$(basename "$file" .md)")
  done
fi

stamp=$(date -u +%Y%m%dT%H%M%SZ)
out_dir="$BENCH_DIR/results/$stamp"
work_dir=$(mktemp -d "${TMPDIR:-/tmp}/cumaru-llm-bench.XXXXXX")
work_dir=$(cd "$work_dir" && pwd -P)
mkdir -p "$out_dir" "$work_dir/bin"
results="$out_dir/results.jsonl"
: > "$results"

revision=$(git -C "$REPO_DIR" rev-parse HEAD)
dirty=false
if [ -n "$(git -C "$REPO_DIR" status --porcelain -- domains skills models)" ]; then
  dirty=true
fi

# Routes the installer's GitHub reads to the local checkout, so a run measures this tree.
ln -s "$BENCH_DIR/lib/curl-local.sh" "$work_dir/bin/curl"
export CUMARU_BENCH_SOURCE="$REPO_DIR"
export CUMARU_BENCH_REVISION="$revision"
export CUMARU_BENCH_INVENTORY="$work_dir/inventory.json"
(
  cd "$REPO_DIR"
  find domains skills models -type f ! -name .DS_Store | LC_ALL=C sort | while read -r path; do
    if [ -x "$path" ]; then mode=100755; else mode=100644; fi
    printf '%s\t%s\n' "$path" "$mode"
  done
) | jq -R -s '{truncated: false, tree: [split("\n")[] | select(length > 0) | split("\t") | {path: .[0], mode: .[1], type: "blob"}]}' \
  > "$CUMARU_BENCH_INVENTORY"

# Creates a fresh scratch project with the scenario's domain and adapter installed, then applies fixture edits.
prepare_project() {
  local meta=$1 adapter=$2 project=$3 domain count index kind path target
  domain=$(jq -r '.domain' "$meta")
  mkdir -p "$project"
  git -C "$project" init -q
  (cd "$project" && PATH="$work_dir/bin:$PATH" cumaru install agent "$adapter" --domain "$domain" >/dev/null)

  count=$(jq '.fixture // [] | length' "$meta")
  index=0
  while [ "$index" -lt "$count" ]; do
    kind=$(jq -r ".fixture[$index] | keys[0]" "$meta")
    case "$kind" in
      remove)
        path=$(jq -r ".fixture[$index].remove" "$meta")
        rm -rf "${project:?}/$path" ;;
      write)
        path=$(jq -r ".fixture[$index].write.path" "$meta")
        mkdir -p "$(dirname "$project/$path")"
        jq -j ".fixture[$index].write.content" "$meta" > "$project/$path" ;;
      copy)
        # Copies a versioned fixture tree from tests/llms/fixtures/ into the project, merging directories.
        path=$(jq -r ".fixture[$index].copy.from" "$meta")
        target=$(jq -r ".fixture[$index].copy.to" "$meta")
        mkdir -p "$project/$target"
        cp -R "$BENCH_DIR/fixtures/$path/." "$project/$target/" ;;
      *)
        printf 'Unknown fixture edit: %s\n' "$kind" >&2
        return 1 ;;
    esac
    index=$((index + 1))
  done
}

# Runs one adapter headless inside the project and writes its raw event stream.
run_adapter() {
  local adapter=$1 project=$2 prompt=$3 raw=$4 bin
  case "$adapter" in
    claude)
      bin=$(command -v claude)
      (cd "$project" && timeout "$run_timeout" "$bin" -p "$prompt" --output-format stream-json --verbose \
        --allowedTools "Read,Glob,Grep,Bash(cumaru tree:*),Bash(cumaru map:*),Bash(cumaru get:*),Bash(cumaru context:*),Bash(cumaru doctor:*),Bash(rg:*),Bash(grep:*)" \
        ${model:+--model "$model"} < /dev/null > "$raw" 2> "$raw.err") ;;
    codex)
      (cd "$project" && timeout "$run_timeout" codex exec --json --sandbox read-only --skip-git-repo-check \
        ${model:+--model "$model"} "$prompt" < /dev/null > "$raw" 2> "$raw.err") ;;
    opencode)
      (cd "$project" && timeout "$run_timeout" opencode --standalone run --archived --format json \
        ${model:+--model "$model"} "$prompt" < /dev/null > "$raw" 2> "$raw.err") ;;
  esac
}

# Reduces an adapter's raw stream to {answer, commands, reads} with project-relative paths.
normalize() {
  local adapter=$1 project=$2 raw=$3 filter
  case "$adapter" in
    claude)
      filter='{
        answer: ([.[] | select(.type == "result") | .result // ""] | join("\n")),
        model: ([.[] | select(.type == "system" and .subtype == "init") | .model] | first // null),
        commands: [.[] | select(.type == "assistant") | .message.content[]? | select(.type == "tool_use")
          | if .name == "Bash" then .input.command
            elif .name == "Grep" or .name == "Glob" then "\(.name) \(.input.pattern) \(.input.path // ".")"
            else empty end],
        reads: [.[] | select(.type == "assistant") | .message.content[]? | select(.type == "tool_use" and .name == "Read") | .input.file_path]
      }' ;;
    codex)
      filter='{
        answer: ([.[] | select(.type == "item.completed" and .item.type == "agent_message") | .item.text] | join("\n")),
        model: null,
        commands: [.[] | select(.type == "item.completed" and .item.type == "command_execution") | .item.command],
        reads: []
      }' ;;
    opencode)
      filter='{
        answer: ([.[] | select(.type == "text") | .part.text] | join("\n")),
        model: null,
        commands: [.[] | select(.type == "tool_use") | .part
          | if .tool == "shell" or .tool == "bash" then .state.input.command
            elif .tool == "grep" or .tool == "glob" then "\(.tool) \(.state.input.pattern) \(.state.input.path // ".")"
            else empty end],
        reads: [.[] | select(.type == "tool_use" and .part.tool == "read") | .part.state.input | (.path // .filePath)]
      }' ;;
  esac
  jq -s "$filter" "$raw" 2>/dev/null \
    | jq --arg root "$project/" '.reads |= map(select(. != null) | ltrimstr($root)) | .commands |= map(select(. != null) | split($root) | join(""))'
}

# Evaluates every scenario check against a normalized run and prints the failed checks.
evaluate() {
  local meta=$1 run=$2
  jq -n --slurpfile meta "$meta" --slurpfile run "$run" '
    $run[0] as $r
    | [$meta[0].checks[]
       | . as $c
       | (if $c.type == "mentions" then ($r.answer | test($c.value; "i"))
          elif $c.type == "not_mentions" then ($r.answer | test($c.value; "i") | not)
          elif $c.type == "reads" then (($r.reads | any(test($c.value)))
                                        or ($r.commands | any(test($c.value))))
          elif $c.type == "first_runs" then ([$r.commands[] | select(test($c.among))] | (length == 0) or (.[0] | test($c.value)))
          elif $c.type == "not_reads" then (($r.reads | any(test($c.value))) or ($r.commands | any(test($c.value))) | not)
          elif $c.type == "runs" then ($r.commands | any(test($c.value)))
          elif $c.type == "not_runs" then ($r.commands | any(test($c.value)) | not)
          else error("unknown check type: \($c.type)") end) as $ok
       | select($ok | not)
       | {type: $c.type, value: $c.value, reason: ($c.reason // null)}]'
}

if [ ${#adapters[@]} -eq 0 ]; then
  requested_all=1
else
  requested_all=0
fi

for id in "${scenarios[@]}"; do
  file="$BENCH_DIR/scenarios/$id.md"
  if [ ! -f "$file" ]; then
    printf 'Unknown scenario: %s\n' "$id" >&2
    exit 2
  fi

  meta="$work_dir/$id.json"
  yq --front-matter=extract -o=json '.' "$file" > "$meta"
  if [ "$(jq -r '.id' "$meta")" != "$id" ]; then
    printf 'Scenario id does not match its file name: %s\n' "$file" >&2
    exit 2
  fi
  prompt=$(jq -r '.prompt' "$meta")
  control=$(jq -r '.control // "positive"' "$meta")
  runs=${repeat_override:-$(jq -r '.repeat' "$meta")}

  if [ "$requested_all" -eq 1 ]; then
    selected=$(jq -r '.adapters[]' "$meta")
  else
    selected=$(printf '%s\n' "${adapters[@]}" | while read -r a; do
      if jq -e --arg a "$a" '.adapters | index($a)' "$meta" >/dev/null; then printf '%s\n' "$a"; fi
    done)
  fi

  for adapter in $selected; do
    if ! command -v "$adapter" >/dev/null 2>&1; then
      jq -nc --arg s "$id" --arg a "$adapter" --arg c "$control" \
        '{scenario: $s, adapter: $a, control: $c, run: null, status: "skipped", reason: "adapter CLI not found"}' >> "$results"
      printf '%s %s skipped (adapter CLI not found)\n' "$id" "$adapter"
      continue
    fi

    run=1
    while [ "$run" -le "$runs" ]; do
      project="$work_dir/projects/$id-$adapter-$run"
      base="$out_dir/$id/$adapter-$run"
      mkdir -p "$out_dir/$id"
      prepare_project "$meta" "$adapter" "$project"

      status=passed
      if ! run_adapter "$adapter" "$project" "$prompt" "$base.raw.jsonl"; then
        status=error
      fi
      normalize "$adapter" "$project" "$base.raw.jsonl" > "$base.json" || printf '{"answer":"","model":null,"commands":[],"reads":[]}\n' > "$base.json"
      if [ "$(jq -r '.answer' "$base.json")" = "" ]; then
        status=error
      fi

      # A check that cannot be evaluated (for example a regex engine limit) is an error, not a failure.
      if ! failed=$(evaluate "$meta" "$base.json" 2> "$base.eval.err"); then
        failed='[{"type":"evaluation","value":"check evaluation failed","reason":null}]'
        status=error
      fi
      if [ "$status" = passed ] && [ "$failed" != "[]" ]; then
        status=failed
      fi

      jq -nc --arg s "$id" --arg a "$adapter" --arg c "$control" --argjson n "$run" --arg st "$status" \
        --argjson f "$failed" --slurpfile r "$base.json" \
        '{scenario: $s, adapter: $a, control: $c, run: $n, status: $st, model: $r[0].model, failed: $f}' >> "$results"
      printf '%s %s run %s: %s\n' "$id" "$adapter" "$run" "$status"

      if [ "$keep" -eq 0 ]; then
        rm -rf "$project"
      fi
      run=$((run + 1))
    done
  done
done

# Writes the per-scenario, per-adapter pass-rate summary next to the transcripts.
jq -rs --arg rev "$revision" --arg dirty "$dirty" --arg stamp "$stamp" --arg model "${model:-default}" '
  "# LLM bench \($stamp)\n",
  "- Source: `\($rev)` (uncommitted domain/skill/model changes: \($dirty))",
  "- Model override: \($model)\n",
  "Positive controls should pass; negative controls should reach 0%.\n",
  "| Scenario | Control | Adapter | Passed | Failed | Error | Skipped | Pass rate |",
  "|---|---|---|---|---|---|---|---|",
  (group_by([.scenario, .adapter])[]
   | . as $g
   | ($g | map(select(.status == "passed")) | length) as $p
   | ($g | map(select(.status == "failed")) | length) as $f
   | ($g | map(select(.status == "error")) | length) as $e
   | ($g | map(select(.status == "skipped")) | length) as $s
   | (if ($p + $f + $e) > 0 then "\((100 * $p / ($p + $f + $e)) | floor)%" else "n/a" end) as $rate
   | "| \($g[0].scenario) | \($g[0].control) | \($g[0].adapter) | \($p) | \($f) | \($e) | \($s) | \($rate) |")
' "$results" > "$out_dir/summary.md"

if [ "$keep" -eq 0 ]; then
  rm -rf "$work_dir"
else
  printf 'Scratch projects kept in %s\n' "$work_dir"
fi
printf 'Summary: %s\n' "$out_dir/summary.md"

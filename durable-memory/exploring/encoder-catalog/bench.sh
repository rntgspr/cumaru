#!/usr/bin/env bash
set -euo pipefail

# Benchmark every catalog encoder on a copy of one adopter: cold warm time, query time, and ranking quality.
# Usage: bench.sh PROJECT [MODEL...]
#   PROJECT  adopter root containing .cumaru/ (copied; the original is never written)
#   MODEL    catalog names to run; default is every name `cumaru model list` returns
# Env: CUMARU_BIN (default cumaru), CUMARU_BENCH_HOME (default ~/.cache/cumaru-encoder-bench),
#      CUMARU_BENCH_QUERIES (default queries.tsv beside this script: query<TAB>expected-path-regex).
# Models download once into CUMARU_BENCH_HOME, which stands in for HOME, so the real
# ~/.cumaru and ~/.config/cumaru.json are untouched.

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT="$(cd "${1:?usage: bench.sh PROJECT [MODEL...]}" && pwd)"
shift
BIN="$(command -v "${CUMARU_BIN:-cumaru}")"
BENCH_HOME="${CUMARU_BENCH_HOME:-$HOME/.cache/cumaru-encoder-bench}"
QUERIES="${CUMARU_BENCH_QUERIES:-$HERE/queries.tsv}"
STAMP="$(date +%Y%m%d-%H%M%S)"
OUT="$BENCH_HOME/results-$STAMP"

# Prints wall-clock seconds with millisecond precision.
now() { perl -MTime::HiRes=time -e 'printf "%.3f\n", time'; }

# Runs cumaru against the bench HOME inside the project copy.
run() { (cd "$WORK" && HOME="$BENCH_HOME" "$BIN" "$@"); }

[[ -d "$PROJECT/.cumaru" ]] || { echo "bench: $PROJECT has no .cumaru/" >&2; exit 1; }
[[ -f "$QUERIES" ]] || { echo "bench: missing $QUERIES" >&2; exit 1; }
mkdir -p "$BENCH_HOME/.config" "$OUT"

WORK="$OUT/project"
rsync -a --exclude node_modules --exclude .git --exclude build --exclude .svelte-kit \
  --exclude .cumaru/.cache "$PROJECT/" "$WORK/"

if [[ $# -eq 0 ]]; then
  # shellcheck disable=SC2046 # catalog names never contain spaces
  set -- $(HOME="$BENCH_HOME" "$BIN" model list | tail -n +3 | cut -f1)
fi

echo "bench: $("$BIN" --version), $(grep -c . "$QUERIES") queries, project copy $WORK"
printf 'model\tquery\trank\tpoints\ttop1\tmargin\n' > "$OUT/queries.tsv"
printf 'model\twarm_s\tquery_s\tscore\ttop1_hits\ttop5_hits\tmean_margin\n' > "$OUT/summary.tsv"

for model in "$@"; do
  HOME="$BENCH_HOME" "$BIN" model pull "$model" >/dev/null

  start=$(now)
  run context --reset --warm >/dev/null 2>&1
  warm=$(echo "$(now) - $start" | bc)

  qtime=0
  while IFS=$'\t' read -r query expected; do
    [[ -z "$query" ]] && continue
    start=$(now)
    rows="$(run context --full "$query" 2>/dev/null || true)"
    qtime=$(echo "$qtime + $(now) - $start" | bc)

    # Rank of the first row whose path matches; points 1 for rank 1, 0.5 within the top 5.
    echo "$rows" | awk -F'\t' -v re="$expected" -v m="$model" -v q="$query" '
      NR == 1 { top = $1; s1 = $2 }
      NR == 2 { s2 = $2 }
      { path = $1; sub(/:[0-9]+,[0-9]+$/, "", path); sub(/^\.\//, "", path)
        if (!rank && path ~ re) rank = NR }
      END { pts = rank == 1 ? 1 : (rank && rank <= 5 ? 0.5 : 0)
            printf "%s\t%s\t%s\t%s\t%s\t%.2f\n", m, q, rank ? rank : "-", pts, top, s1 - s2 }' \
      >> "$OUT/queries.tsv"
  done < "$QUERIES"

  awk -F'\t' -v m="$model" -v w="$warm" -v t="$qtime" '
    $1 == m { n++; p += $4; if ($3 == 1) h1++; if ($3 != "-" && $3 <= 5) h5++; g += $6 }
    END { printf "%s\t%.1f\t%.1f\t%.1f/%d\t%d\t%d\t%.2f\n", m, w, t, p, n, h1, h5, g / n }' \
    "$OUT/queries.tsv" >> "$OUT/summary.tsv"
  tail -n 1 "$OUT/summary.tsv"
done

echo
column -t -s $'\t' "$OUT/summary.tsv"
echo
echo "bench: per-query rows in $OUT/queries.tsv"

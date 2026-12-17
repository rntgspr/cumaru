#!/usr/bin/env bash
set -eu

# Serves Cumaru's GitHub source URLs from the local checkout in $CUMARU_BENCH_SOURCE,
# preserving cURL's trailing HTTP-status contract; every other URL is refused.
url="${!#}"
source_dir="$CUMARU_BENCH_SOURCE"
revision="$CUMARU_BENCH_REVISION"
case "$url" in
  https://api.github.com/repos/rntgspr/cumaru/commits/main)
    printf '{"sha":"%s"}200' "$revision" ;;

  "https://api.github.com/repos/rntgspr/cumaru/git/trees/$revision?recursive=1")
    cat "$CUMARU_BENCH_INVENTORY"
    printf 200 ;;

  "https://raw.githubusercontent.com/rntgspr/cumaru/$revision/"*)
    path=${url#"https://raw.githubusercontent.com/rntgspr/cumaru/$revision/"}
    case "/$path/" in */../*|*/./*) exit 1 ;; esac
    if [ ! -f "$source_dir/$path" ]; then
      printf 404
      exit 22
    fi
    cat "$source_dir/$path"
    printf 200 ;;

  *)
    printf 'Network forbidden in the LLM bench installer: %s\n' "$url" >&2
    exit 1 ;;
esac

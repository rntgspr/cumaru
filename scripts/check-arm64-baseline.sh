#!/usr/bin/env bash
# Prove a Linux ARM64 Cumaru binary runs on an ARMv8.0 CPU without FP16.
#
# Usage: scripts/check-arm64-baseline.sh <binary> [model-dir]
#
# Runs the binary under qemu-aarch64 emulating a Cortex-A53 (no fphp/asimdhp).
# First proves the emulator traps an FP16 instruction, so a passing run means
# no FP16 instruction executed. With model-dir (an installed encoder package
# such as ~/.cumaru/bge-micro-v2) it also exercises encoder inference.
# This is a simulation; it is not evidence from real non-FP16 hardware.

set -euo pipefail

binary="$(realpath "${1:?usage: check-arm64-baseline.sh <binary> [model-dir]}")"
model="${2:-}"
cpu=cortex-a53
qemu="$(command -v qemu-aarch64 || command -v qemu-aarch64-static || true)"
[[ -n "$qemu" ]] || { echo "check-arm64-baseline: qemu-aarch64 not found" >&2; exit 2; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Fail unless the emulated CPU really rejects FP16 arithmetic.
cc="$(command -v musl-gcc || command -v cc || true)"
if [[ -n "$cc" ]]; then
  printf 'int main(void){__asm__ volatile(".arch armv8.2-a+fp16\\n fadd h0,h0,h0");return 0;}\n' > "$work/probe.c"
  "$cc" -static -o "$work/probe" "$work/probe.c"
  if { "$qemu" -cpu "$cpu" "$work/probe"; } 2>/dev/null; then
    echo "check-arm64-baseline: $cpu emulation does not trap FP16; check is meaningless" >&2
    exit 1
  fi
else
  echo "check-arm64-baseline: no C compiler; FP16 trap probe skipped" >&2
fi

# Exercise version, help and context ranking on the non-FP16 CPU.
mkdir -p "$work/project/.cumaru" "$work/home/.cumaru"
printf '# Egg recipes\n\nBoil eggs for six minutes.\n' > "$work/project/.cumaru/eggs.md"
printf '# Tax forms\n\nFile the annual return.\n' > "$work/project/.cumaru/tax.md"
[[ -z "$model" ]] || cp -R "$model" "$work/home/.cumaru/"

run() { (cd "$work/project" && HOME="$work/home" "$qemu" -cpu "$cpu" "$binary" "$@"); }

run --version
run help >/dev/null
ranked="$(run context 'look for egg recipes' 2>/dev/null)"
[[ "$(head -n 1 <<< "$ranked")" == eggs.md* ]] || { echo "check-arm64-baseline: unexpected ranking: $ranked" >&2; exit 1; }

echo "check-arm64-baseline: ok on emulated $cpu${model:+ with encoder $(basename "$model")}"

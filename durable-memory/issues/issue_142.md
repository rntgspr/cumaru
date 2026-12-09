---
name: verify-homebrew-platforms
description: Observe brew install and test on every supported platform
status: open
priority: medium
---

# Issue 142: Verify Homebrew installation on every supported platform

[GitHub issue 20](https://github.com/rntgspr/cumaru/issues/20).

The published `rntgspr/tap/cumaru` formula selects four release assets, but only
the 0.10.0 candidate was installed and tested, on macOS ARM64 in an isolated
prefix. The 0.10.2 formula was published after checksum and `brew style` checks
only. macOS Intel, Linux ARM64, and Linux x86_64 installation is simulated, not
observed.

## Risk

- A platform-specific asset, dependency, or launcher defect ships to brew users
  while the formula reports success on the maintainer's machine only.
- The Linux ARM64 FP16 gate rejects or admits the wrong CPUs in practice.

## Required invariant

On every supported platform, `brew install rntgspr/tap/cumaru` installs the
matching verified executable, `brew test` passes, and unsupported Linux ARM64
CPUs are refused before installation.

## Work

1. Run `brew install`, `brew test`, and `brew audit --strict` from the published
   tap in disposable environments for macOS ARM64/Intel and Linux ARM64/Intel.
2. On Linux ARM64, observe one FP16-capable CPU succeeding and one reported
   without `fphp`/`asimdhp` being refused.
3. Record observed evidence in the Rust specification's Homebrew section and the
   packaging README.

## Tests

- Each platform reports `cumaru <formula version>`, passes `brew test`, and leaves
  `~/.cumaru`, `~/.config/cumaru.json`, and project bytes unchanged after
  `brew uninstall`.
- An unsupported Linux ARM64 CPU fails with the FP16 message and installs nothing.

## Two Linux ARM64 assets (core side, 2026-12-08)

Renato's decision: ship an ARMv8.0 baseline and an FP16-optimized Linux ARM64
asset, with Homebrew selecting between them. The tap and formula belong to the
tap owner; the core owns the assets, checks and the contract in the
[Homebrew distribution](../specs/rust.md#homebrew-distribution) section.

- The release matrix builds `cumaru-aarch64-unknown-linux-musl` (baseline, no
  `+fp16`) and `cumaru-aarch64-unknown-linux-musl-fp16` (`+fp16`). It publishes
  five assets. Installer, upgrade and npm consumers keep the unsuffixed name.
- gemm-f16 0.17/0.18 already dispatch FP16 kernels through
  `is_aarch64_feature_detected!`. A current stable toolchain (rustc 1.100.1)
  builds the baseline without `+fp16`, in both Alpine and a CI-like Ubuntu
  24.04 with `musl-gcc`. The original assembler failure no longer reproduces.
- Simulated, not real hardware: under qemu emulating a Cortex-A53, which traps
  `fadd h0,h0,h0`, the baseline passed version, help, lightweight ranking and
  bge-micro-v2 encoder ranking. The FP16 build also passed the same paths.
- Trade-off: the encoder runs in F32, so neither build executed an FP16
  instruction on the exercised paths. The optimized asset shows no measured
  benefit today. It is kept per the decision, but a baseline-only release would
  be simpler.

- The tap owner adopted the selection contract (load-time choice, no refusal).
  With these 0.15.6 test artifacts, `brew install`, `brew test` and
  `brew audit --strict` passed in a linux/arm64 container on both paths. The
  baseline path used a faked cpuinfo, so this is container evidence on an
  FP16-capable host. The formula bump waits for the first release after 0.15.6.

Still open: install, `brew test` and audit on each platform; a real non-FP16
ARM64 host; and the formula change, owned by the tap.

## References

- [Published formula](https://github.com/rntgspr/homebrew-tap/blob/main/Formula/cumaru.rb)
- [Homebrew distribution contract](../specs/rust.md#homebrew-distribution)
- [Packaging README](../../packaging/homebrew/README.md)
- [Release 0.10.2](https://github.com/rntgspr/cumaru/releases/tag/0.10.2)

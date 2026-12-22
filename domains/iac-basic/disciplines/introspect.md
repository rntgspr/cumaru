---
human_revised: false
name: introspect
applies-when: the agent finishes a task or a substantive addition it authored in code or prose
strictness: 9/10
summary: "Before closing a task or substantive addition, reread your code or prose in context. Check whether a simpler approach meets the same requirements and whether names, structure, and layout make intent clear. Fix issues in scope and rerun affected checks."
---

# Introspect before closing

**Gate.** Before marking a task or substantive addition complete, reread the
change and its surroundings as a maintainer would.

1. Check that the result fulfills the request and preserves required behavior
   and meaning. Consider whether an existing mechanism or a simpler approach
   would achieve the same result with less complexity.
2. Check that intent is visible in names, structure, and layout. Follow the
   execution path in code or the argument in prose. Look for needless
   indirection, repetition, dense expressions, or buried decisions.
3. Fix concrete problems within scope and rerun the checks affected by the
   revision. Report material trade-offs and verification gaps in the normal
   handoff.

**Red flags.** Cosmetic churn, speculative abstractions, unrelated refactors,
and declaring a solution optimal without evidence.

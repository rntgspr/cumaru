---
name: kimi-code-agent-adapter
description: Expose Cumaru through a native Kimi Code CLI adapter
status: open
priority: medium
---

# Issue 186: Add a Kimi Code CLI agent adapter

Cumaru has native adapters for Claude and Codex. Kimi Code CLI 2.10.1 supports
the lifecycle events used by those adapters and loads hooks from user
configuration or plugins.

## Risk

- User-wide hook registration could activate Cumaru in unrelated projects or
  interfere with existing Kimi hooks.

## Required invariant

An explicit Kimi adapter install provides native Cumaru instructions, skills,
and hooks for that project. Refresh is idempotent, and clear or uninstall
removes only Cumaru-owned artifacts.

## Work

1. Confirm Kimi's native skill paths and hook matcher, input, and output
   contracts. Use `SessionStart` for bootstrap, `UserPromptSubmit` for the
   discipline digest, and `PreToolUse` for the existing shell-read guard.
2. Add the `kimi` target to install, agent update (preview, apply, and clear),
   doctor discovery, and uninstall cleanup.
3. Document hook registration and ownership in the adapter specification and
   public adapter guide. If registration is user-wide, gate execution to
   projects with the Kimi adapter installed.

## Tests

- Verify install and repeated refresh produce one set of managed entries, and
  clear and uninstall preserve unrelated Kimi configuration.
- Verify hooks registered at user scope, if used, have no effect in a project
  without the Kimi adapter.

## References

- [Kimi Code CLI hooks](https://github.com/MoonshotAI/kimi-code/blob/main/docs/en/customization/hooks.md)
- [Cumaru adapter specification](../specs/agent-adapters.md)
- [Public adapter guide](../../docs/agent-adapters.md)

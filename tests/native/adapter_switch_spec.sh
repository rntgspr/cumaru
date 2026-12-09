Include tests/native/helpers.sh

# Installs codex, adds claude, then clears codex, leaving claude and adopter files.
switch_codex_to_claude() {
  cli install agent codex --domain "$1" >/dev/null 2>&1 || return
  cli update agent claude --apply >/dev/null 2>&1 || return
  cli update agent codex --clear >/dev/null 2>&1
}

# Lists regular files left under adapter surfaces; empty directories may remain by contract.
adapter_files() {
  (cd "$PROJECT" && find .agents .claude .codex -type f 2>/dev/null | LC_ALL=C sort)
}

Describe 'native adapter switch and cleanup across every distributed domain'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  Parameters
    ai-ccn
    design-as-code
    focus
    homebrew-management
    iac-basic
    qa-basic
    sdlc-full
    sdlc-light
    vault-memory
  End

  It "switches $1 from codex to claude, clearing only codex-owned entries"
    printf 'keep\n' > "$PROJECT/notes.txt"
    When call switch_codex_to_claude "$1"
    The status should be success
    The path "$PROJECT/CLAUDE.md" should be file
    The path "$PROJECT/.claude/skills/cumaru-role/SKILL.md" should be file
    The contents of file "$PROJECT/.claude/settings.json" should include 'cumaru hooks session'
    The path "$PROJECT/.agents/skills/cumaru-role/SKILL.md" should not be exist
    The path "$PROJECT/.codex/hooks.json" should not be exist
    The contents of file "$PROJECT/AGENTS.md" should not include 'CUMARU-HOOK'
    The contents of file "$PROJECT/.cumaru/config.yaml" should not include 'agent:'
    The result of function uninstall_and_read should equal keep
    The path "$PROJECT/CLAUDE.md" should not be exist
    The result of function adapter_files should be blank
  End
End

Include tests/native/helpers.sh

# Installs one adapter, then replaces one native file with malformed state.
adapter_break() {
  cli install agent "$1" --domain sdlc-light >/dev/null 2>&1
  mkdir -p "$(dirname "$PROJECT/$2")"
  printf '%b' "$3" > "$PROJECT/$2"
}

Describe 'native adapter state matrix'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  Parameters
    claude CLAUDE.md '<!-- BEGIN CUMARU-HOOK -->\nx\n' 'unclosed Cumaru instruction block'
    claude .claude/settings.json '[1]' 'adapter config must be a JSON object'
    claude .claude/settings.json '{"hooks":{"SessionStart":[1]}}' 'SessionStart entries must be objects'
    codex AGENTS.md '<!-- END CUMARU-HOOK -->\n' 'unmatched Cumaru instruction closer'
    codex .codex/hooks.json '{bad' 'key must be a string'
    opencode .opencode/opencode.json '{"instructions":"x"}' 'OpenCode instructions must be an array'
    none .agents/AGENTS.md '<!-- BEGIN CUMARU-HOOK -->\n<!-- BEGIN CUMARU-HOOK -->\n<!-- END CUMARU-HOOK -->\n' 'nested Cumaru instruction blocks'
  End

  It "rejects $1 refresh over malformed $2 without mutation"
    adapter_break "$1" "$2" "$3"
    before=$(snapshot)
    When call cli update agent "$1" --apply
    The status should equal 1
    The output should not include 'updated:'
    The error should include "cumaru update: $2: $4"
    The value "$(snapshot)" should equal "$before"
  End

  It "rejects $1 clear over malformed $2 without mutation"
    adapter_break "$1" "$2" "$3"
    before=$(snapshot)
    When call cli update agent "$1" --clear
    The status should equal 1
    The output should be blank
    The error should include "cumaru update: $2: $4"
    The value "$(snapshot)" should equal "$before"
  End

  It "rejects uninstall over malformed $1 $2 without mutation"
    adapter_break "$1" "$2" "$3"
    before=$(snapshot)
    When call cli uninstall --yes
    The status should equal 1
    The output should be blank
    The error should include "cumaru uninstall: $2: $4"
    The value "$(snapshot)" should equal "$before"
  End

  It "rejects $1 install over pre-existing malformed $2 without mutation"
    mkdir -p "$(dirname "$PROJECT/$2")"
    printf '%b' "$3" > "$PROJECT/$2"
    before=$(snapshot)
    When call cli install agent "$1" --domain sdlc-light
    The status should equal 1
    The output should not include 'Installed'
    The error should include "$2: $4"
    The value "$(snapshot)" should equal "$before"
  End
End

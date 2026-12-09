Include tests/native/helpers.sh

# Installs a renamed tree with the Claude adapter and warms doctor's daily reference cache.
root_setup() {
  native_setup
  export CUMARU_ROOT=.knowledge
  cli install agent claude >/dev/null 2>&1 || return
  cli doctor >/dev/null 2>&1
  return 0
}

# Clears the selector so later examples see the default tree.
root_cleanup() {
  unset CUMARU_ROOT
  native_cleanup
}

Describe 'native CUMARU_ROOT tree selector (issue 183)'
  AfterEach 'root_cleanup'

  It 'installs only inside the selected tree and points the adapter at it'
    root_setup
    When call test -f "$PROJECT/.knowledge/config.yaml"
    The status should be success
    The path "$PROJECT/.cumaru" should not be exist
    The contents of file "$PROJECT/CLAUDE.md" should include '@.knowledge/index.md'
    The contents of file "$PROJECT/CLAUDE.md" should not include '.cumaru/'
    The contents of file "$PROJECT/.claude/settings.json" should include '"CUMARU_ROOT=.knowledge cumaru hooks session"'
  End

  It 'runs doctor and tree against the selected tree'
    root_setup
    When call cli doctor
    The status should be success
    The output should include 'Summary: 0 error(s)'
  End

  It 'navigates the selected tree'
    root_setup
    When call cli tree .
    The status should be success
    The output should include 'disciplines'
  End

  It 'refreshes the adapter twice without drift or a default tree'
    root_setup
    git_baseline
    cli update agent claude --apply >/dev/null 2>&1
    first=$(snapshot)
    When call cli update agent claude --apply
    The status should be success
    The output should be present
    The error should be present
    The value "$(snapshot)" should equal "$first"
    The path "$PROJECT/.cumaru" should not be exist
  End

  It 'emits session context from the selected tree for a prefixed hook'
    root_setup
    When call cli hooks session
    The status should be success
    The output should include '## Discipline: .knowledge/disciplines/'
  End

  It 'clears prefixed hooks on uninstall'
    root_setup
    When call cli uninstall --yes
    The status should be success
    The output should be present
    The path "$PROJECT/.knowledge" should not be exist
    The path "$PROJECT/.claude/settings.json" should not be exist
  End

  Context 'invalid selector'
  Parameters
    ../outside
    /abs
    a/b
    ..
  End

  It "rejects $1 before any read or write"
    native_setup
    export CUMARU_ROOT="$1"
    before=$(snapshot)
    When call cli install
    The status should equal 2
    The error should include 'CUMARU_ROOT must be one relative directory name'
    The value "$(snapshot)" should equal "$before"
  End
  End

  It 'keeps the default tree when the selector is empty'
    native_setup
    export CUMARU_ROOT=
    When call cli install
    The status should be success
    The output should include 'into .cumaru/'
    The path "$PROJECT/.cumaru/config.yaml" should be file
  End
End

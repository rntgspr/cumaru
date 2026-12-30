Include tests/native/helpers.sh

# Focus leaves created from shipped templates stay doctor-healthy, and every adapter receives the sources skill.

# Copies one focus template to a leaf and replaces its frontmatter summary and optional fields.
focus_leaf() {
  cp "$PROJECT/.cumaru/templates/$1.md" "$PROJECT/.cumaru/$2" || return
  perl -pi -e "s/^summary: .*/summary: $3/; s/^group: .*/group: ${4:-follow}/" "$PROJECT/.cumaru/$2"
}

Describe 'native focus templates'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  # Creates a proposed directive from the template and runs doctor.
  directive_leaf() {
    cli install --domain focus >/dev/null 2>&1 || return
    focus_leaf directive directives/reliability.md 'Keep production reliability ahead of feature work.' || return
    cli doctor --quiet
  }

  It 'turns the directive template into a doctor-healthy leaf'
    When call directive_leaf
    The status should equal 0
    The output should include 'Summary: 0 error(s), 0 warning(s)'
  End

  # Simulates a source scan: one source, one updated thread, one created thread, doctor after each step.
  sources_run() {
    cli install --domain focus >/dev/null 2>&1 || return
    focus_leaf source sources/jira-platform.md 'Platform Jira project issues read for triage.' || return
    focus_leaf thread threads/A1B2C3.md 'Existing platform ticket awaiting a source scan.' || return
    cli doctor --quiet || return
    focus_leaf thread threads/A1B2C3.md 'Platform ticket updated by a source scan.' today || return
    focus_leaf thread threads/D4E5F6.md 'New platform ticket found by a source scan.' || return
    cli doctor --quiet
  }

  It 'stays doctor-healthy after a scan updates one thread and creates one'
    When call sources_run
    The status should equal 0
    The output should include 'Summary: 0 error(s), 0 warning(s)'
  End
End

Describe 'native focus sources skill per adapter'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  Parameters
    none .agents/skills .agents/commands
    claude .claude/skills ''
    codex .agents/skills ''
    opencode .opencode/skills .opencode/commands
  End

  # Installs focus for one adapter and checks the sources skill and launcher paths.
  sources_installed() {
    cli install agent "$1" --domain focus >/dev/null 2>&1 || return
    test -f "$PROJECT/$2/cumaru-sources/SKILL.md" || return
    test -z "$3" || test -f "$PROJECT/$3/cumaru/sources.md"
  }

  It "installs cumaru-sources for $1"
    When call sources_installed "$1" "$2" "$3"
    The status should equal 0
  End
End

Describe 'native focus contract values and placeholders'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  It 'warns when a leaf keeps the template placeholder summary'
    cli install --domain focus >/dev/null 2>&1
    cp "$PROJECT/.cumaru/templates/directive.md" "$PROJECT/.cumaru/directives/verbatim.md"
    When call cli doctor
    The status should equal 0
    The output should include "directives/verbatim.md: summary keeps the template placeholder 'Replace with a short navigation summary of the directive.'"
  End

  It 'rejects a value outside a closed set and accepts a declared one'
    cli install --domain focus >/dev/null 2>&1
    focus_leaf source sources/bogus.md 'Source with an undeclared lifecycle status value.'
    focus_leaf source sources/paused.md 'Source kept but not read by the collection step.'
    perl -pi -e 's/^status: .*/status: bogus/' "$PROJECT/.cumaru/sources/bogus.md"
    perl -pi -e 's/^status: .*/status: paused/' "$PROJECT/.cumaru/sources/paused.md"
    When call cli doctor
    The status should equal 1
    The output should include "sources/bogus.md: status value 'bogus' is not one of: active, paused"
    The output should not include 'sources/paused.md: status'
  End
End

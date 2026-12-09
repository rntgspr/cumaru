Include tests/native/helpers.sh

# Installs one domain and warms doctor's daily reference cache so later runs do not write it.
domain_setup() {
  native_setup
  cli install --domain "$1" >/dev/null 2>&1 || return
  cli doctor >/dev/null 2>&1
  return 0
}

Describe 'native doctor required disciplines (issue 176)'
  AfterEach 'native_cleanup'

  Context 'missing declared or universal discipline'
  Parameters
    __base disciplines/cumaru-first.md
    sdlc-light disciplines/cumaru-first.md
    sdlc-light disciplines/verification.md
  End

  It "fails $1 when $2 is missing"
    domain_setup "$1"
    rm "$PROJECT/.cumaru/$2"
    before=$(snapshot)
    When call cli doctor
    The status should equal 1
    The output should include '[error] Navigation, summaries, and discipline metadata'
    The output should include "$2: required discipline is missing"
    The value "$(snapshot)" should equal "$before"
  End
  End

  It 'keeps an intact __base install clean'
    domain_setup __base
    When call cli doctor
    The status should be success
    The output should include 'Summary: 0 error(s)'
    The output should not include 'required discipline is missing'
  End

  It 'accepts an extra adopter discipline that domain.md does not declare'
    domain_setup sdlc-light
    sed 's/^summary: .*/summary: Adopter-only discipline that the domain table does not declare./' "$PROJECT/.cumaru/disciplines/kiss.md" > "$PROJECT/.cumaru/disciplines/adopter-extra.md"
    When call cli doctor
    The status should be success
    The output should include 'Summary: 0 error(s)'
    The output should not include 'required discipline is missing'
  End
End

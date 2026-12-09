Include tests/native/helpers.sh

# Installs sdlc-light into a stubbed scratch project.
adopter_setup() {
  native_setup
  cli install --domain sdlc-light >/dev/null 2>&1
}

# Runs migrate twice, failing unless both runs print identical bytes.
migrate_twice() {
  first=$(cli migrate) || return
  second=$(cli migrate) || return
  [ "$first" = "$second" ] || return 9
  printf '%s\n' "$first"
}

# Runs version outside any adopter.
version_outside() { (cd "$NATIVE_TMP" && "$CLI" version); }

Describe 'native version drift report (issue 180)'
  BeforeEach 'adopter_setup'
  AfterEach 'native_cleanup'

  Parameters
    ':' 'config status: up to date' 'config drift: no'
    'perl -pi -e "s/^version: 9/version: 8/" .cumaru/config.yaml' 'config status: outdated' 'config drift: yes'
    'perl -pi -e "s/^version: 9/version: 10/" .cumaru/config.yaml' 'config status: ahead' 'config drift: yes'
    'printf "bogus: 1\n" >> .cumaru/config.yaml' 'config status: drift' 'config drift: yes'
  End

  It "reports $2 without changing the project"
    (cd "$PROJECT" && eval "$1")
    before=$(snapshot)
    When call cli version
    The status should be success
    The output should include 'domain:   sdlc-light'
    The output should include 'latest config: 9'
    The output should include "$2"
    The output should include "$3"
    The value "$(snapshot)" should equal "$before"
  End
End

Describe 'native version without an adopter (issue 180)'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  It 'prints only the CLI identity and makes no request'
    When call version_outside
    The status should be success
    The output should include 'version:'
    The output should not include 'domain:'
    The contents of file "$CUMARU_TEST_REQUESTS" should equal ''
  End
End

Describe 'native migrate delivery (issue 180)'
  BeforeEach 'adopter_setup'
  AfterEach 'native_cleanup'

  It 'prints identical read-only instructions across two runs'
    before=$(snapshot)
    When call migrate_twice
    The status should be success
    The output should start with '# Migration'
    The output should include 'changes nothing and has no `--apply`'
    The output should not start with '---'
    The value "$(snapshot)" should equal "$before"
  End

  It 'refuses outside an adopted project without writing'
    rm -rf "$PROJECT/.cumaru"
    before=$(snapshot)
    When call cli migrate
    The status should equal 1
    The error should include 'no installed .cumaru/config.yaml'
    The value "$(snapshot)" should equal "$before"
  End
End

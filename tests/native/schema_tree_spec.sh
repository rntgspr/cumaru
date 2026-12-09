Include tests/native/helpers.sh

# Inserts one root entry before the exploring pillar of the installed config.
root_entry() {
  ENTRY=$1 perl -pi -e 's{^  exploring:}{  $ENV{ENTRY}\n  exploring:}' "$PROJECT/.cumaru/config.yaml"
}

# Runs doctor then update preview, returning their shared status or 9 when they disagree.
preview_and_doctor() {
  cli doctor
  first=$?
  cli update
  test "$?" = "$first" && return "$first"
  return 9
}

Describe 'native schema and tree resolution matrix adapted from legacy schema and tree specs'
  BeforeEach 'doctor_setup'
  AfterEach 'native_cleanup'

  Context 'config preflight refusals'
  Parameters
    "printf 'bogus: 1\n' >> .cumaru/config.yaml" "('bogus' was unexpected)"
    "printf 'agent: claude\n' >> .cumaru/config.yaml" "('agent' was unexpected)"
    "perl -pi -e 's/^meta: \{/meta: {retention: {years: 7}, /' .cumaru/config.yaml" "/meta: Additional properties are not allowed ('retention' was unexpected)"
    "perl -pi -e 's/specification_dir: specs/specification_dir: [specs, specs]/' .cumaru/config.yaml" '/meta/specification_dir:'
    "perl -pi -e 's/specification_dir: specs/specification_dir: []/' .cumaru/config.yaml" '/meta/specification_dir:'
    "root_entry 'evil: {frontmatter: {status: true}}'" '/root/evil/frontmatter/status: true is not of type "object"'
    "root_entry 'evil: {path: ../escape}'" 'unsafe config path: ../escape'
    "root_entry 'evil: {path: /abs}'" 'unsafe config path: /abs'
    "root_entry 'evil: {path: .hidden}'" 'unsafe config path: .hidden'
    "root_entry 'dup: {path: specs}'" 'config destination collision: specs/index.md'
    "mv .cumaru/roles ../roles && ln -s ../../roles .cumaru/roles" 'symlinked config destination: roles'
    "printf 'version: [x\n' > .cumaru/config.yaml" 'cannot parse .cumaru/config.yaml'
  End
  It "refuses doctor and update before checks: $2"
    (cd "$PROJECT" && eval "$1")
    before=$(snapshot)
    When call preview_and_doctor
    The status should equal 1
    The output should not include '[ok]'
    The error should include "cumaru doctor: "
    The error should include "cumaru update: "
    The error should include "$2"
    The value "$(snapshot)" should equal "$before"
  End
  End

  It 'reports a missing required literal entry inside the doctor report'
    rm "$PROJECT/.cumaru/domain.md"
    before=$(snapshot)
    When call cli doctor
    The status should equal 1
    The output should include '[error] Configured v9 tree contracts'
    The output should include 'domain.md: required config entry is missing'
    The output should include '[ok] Balanced semantic tags'
    The error should be blank
    The value "$(snapshot)" should equal "$before"
  End

  It 'keeps update refusing a missing required literal entry'
    rm "$PROJECT/.cumaru/domain.md"
    before=$(snapshot)
    When call cli update
    The status should equal 1
    The error should include 'required config entry is missing: domain.md'
    The output should be present
    The value "$(snapshot)" should equal "$before"
  End

  It 'resolves a renamed pillar with literal precedence through doctor'
    mkdir -p "$PROJECT/.cumaru/custom"
    spec_leaf "$PROJECT/.cumaru/custom/index.md" custom
    spec_leaf "$PROJECT/.cumaru/custom/literal.md" literal
    spec_leaf "$PROJECT/.cumaru/custom/wild.md" wild
    root_entry "renamed: {path: custom, literal.md: {frontmatter: {literal: {}}}, '*.md': {frontmatter: {wildcard: {}}}}"
    before=$(snapshot)
    When call cli doctor
    The status should equal 1
    The output should include "custom/literal.md: missing required frontmatter field 'literal'"
    The output should not include "custom/literal.md: missing required frontmatter field 'wildcard'"
    The output should include "custom/wild.md: missing required frontmatter field 'wildcard'"
    The value "$(snapshot)" should equal "$before"
  End
  Context 'config reconciliation preview'
  Parameters
    "printf 'bogus: 1\n' >> .cumaru/config.yaml" 'removed: /bogus (property is not allowed by the global model)'
    "printf 'x-project: {}\n' >> .cumaru/config.yaml" 'removed: /x-project (property is not allowed by the global model)'
    "perl -pi -e 's/^meta: \{/meta: {x-provider: {}, /' .cumaru/config.yaml" 'removed: /meta/x-provider (property is not allowed by the global model)'
    "perl -pi -e 's/values: \[platform, meta\]/values: [web, platform, meta]/' .cumaru/config.yaml" '"web",'
    "ENTRY='reviews: {framework: true, optional: true}' perl -pi -e 's{^  exploring:}{  \$ENV{ENTRY}\n  exploring:}' \"\$CUMARU_TEST_SOURCE/domains/sdlc-light/config.yaml\"" '"reviews": {'
  End
  It "previews the reconciled candidate without mutation: $2"
    (cd "$PROJECT" && eval "$1")
    before=$(snapshot)
    When call cli update config
    The status should be success
    The output should include "$2"
    The error should be blank
    The value "$(snapshot)" should equal "$before"
  End
  End

  It 'blocks a permitted invalid value instead of reconciling it away'
    perl -pi -e 's/required_heading: h1/required_heading: 42/' "$PROJECT/.cumaru/config.yaml"
    before=$(snapshot)
    When call cli update config
    The status should equal 1
    The output should include 'source: main'
    The error should include '/rules/markdown/required_heading: 42 is not of type "string"'
    The value "$(snapshot)" should equal "$before"
  End

  It 'names the config file when reconciliation input is malformed'
    printf 'version: [x\n' > "$PROJECT/.cumaru/config.yaml"
    before=$(snapshot)
    When call cli update config
    The status should equal 1
    The output should be blank
    The error should include 'cumaru update: cannot parse .cumaru/config.yaml:'
    The value "$(snapshot)" should equal "$before"
  End

  It 'rejects config apply as a usage error'
    before=$(snapshot)
    When call cli update config --apply
    The status should equal 2
    The output should be blank
    The error should include 'config reconciliation is read-only'
    The value "$(snapshot)" should equal "$before"
  End
End

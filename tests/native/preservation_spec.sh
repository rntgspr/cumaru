Include tests/native/helpers.sh

Describe 'native version gate adapted from legacy update/version_gate_spec.sh'
  BeforeEach 'replay_setup'
  AfterEach 'native_cleanup'

  Parameters
    version 10 'main config version differs; use cumaru migrate'
    version 8 'main config version differs; use cumaru migrate'
    version 9.1 'main config version differs; use cumaru migrate'
    domain other-domain 'main domain differs from installed domain'
    meta '{specification_dir: specs, future: {key: true}}' 'main domain config is newer than this cumaru binary'
  End
  It "refuses main $1 $2 before planning and changes no project byte"
    printf '\nChanged framework prose.\n' >> "$REPLAY_TARGET"
    source_config_set "$1" "$2"
    before=$(snapshot)
    When call cli update --apply
    The status should equal 1
    The output should be blank
    The error should include "$3"
    The value "$(snapshot)" should equal "$before"
  End
End

Describe 'native tracker provenance adapted from legacy intake/design tracker suites'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  Parameters
    sdlc-full intake-ticket.md intake/LIN-101.md intake/JIR-202.md
    iac-basic intake-ticket.md intake/LIN-101/index.md intake/JIR-202/index.md
    qa-basic intake-ticket.md intake/LIN-101/index.md intake/JIR-202/index.md
    design-as-code intake-brief.md intake/LIN-101.md intake/JIR-202.md
  End
  It "keeps mixed Linear and Jira items byte-identical while $1 refreshes its intake index idempotently"
    cli install agent codex --domain "$1" >/dev/null 2>&1
    tracker_item "$2" LIN-101 "$3" linear
    tracker_item "$2" JIR-202 "$4" jira
    sed 's/^summary:.*/summary: Stale framework intake summary that update must replace canonically./' \
      "$PROJECT/.cumaru/intake/index.md" > "$NATIVE_TMP/index.md"
    mv "$NATIVE_TMP/index.md" "$PROJECT/.cumaru/intake/index.md"
    git_baseline
    items=$(cd "$PROJECT/.cumaru" && cksum "$3" "$4")
    When call tracker_refresh_twice
    The status should equal 0
    The value "$(cd "$PROJECT/.cumaru" && cksum "$3" "$4")" should equal "$items"
    The contents of file "$PROJECT/.cumaru/intake/index.md" should not include 'Stale framework intake summary'
    The value "$(grep -c '^tracker:' "$PROJECT/.cumaru/intake/index.md")" should equal 0
    The contents of file "$PROJECT/.cumaru/$3" should include 'tracker: linear'
    The contents of file "$PROJECT/.cumaru/$4" should include 'tracker: jira'
  End
End

Describe 'native recovery and postcheck regressions adapted from legacy update/transaction_spec.sh'
  BeforeEach 'replay_setup'
  AfterEach 'native_cleanup'

  It 'refuses a Git project without a committed baseline and changes no byte'
    printf '\nChanged framework prose.\n' >> "$REPLAY_TARGET"
    (cd "$PROJECT" && git init -q)
    before=$(snapshot)
    When call cli update roles/lead.md --apply
    The status should equal 1
    The output should not include 'updated:'
    The error should include 'clean'
    The value "$(snapshot)" should equal "$before"
  End

  It 'refuses a Git project whose .cumaru tree is ignored instead of committed'
    printf '\nChanged framework prose.\n' >> "$REPLAY_TARGET"
    printf '.cumaru/\n' > "$PROJECT/.gitignore"
    git_baseline
    before=$(snapshot)
    When call cli update roles/lead.md --apply
    The status should equal 1
    The output should not include 'updated:'
    The error should include 'committed tracked Cumaru baseline'
    The value "$(snapshot)" should equal "$before"
  End

  It 'reports a failed doctor postcheck and leaves the publication for review'
    printf '# No frontmatter\n' > "$CUMARU_TEST_SOURCE/domains/sdlc-light/roles/lead.md"
    When call cli update roles/lead.md --apply
    The status should equal 1
    The output should include 'replace: .cumaru/roles/lead.md'
    The error should include 'doctor postcheck failed; published changes remain'
    The contents of file "$REPLAY_TARGET" should equal '# No frontmatter'
  End
End

Describe 'native wildcard ownership and no-op content adapted from legacy v9_ownership/content suites'
  BeforeEach 'replay_setup'
  AfterEach 'native_cleanup'

  It 'reports an up-to-date tree and changes no byte'
    git_baseline
    before=$(snapshot)
    When call cli update --apply
    The status should be success
    The output should include 'up to date'
    The error should not include 'cumaru update:'
    The value "$(snapshot)" should equal "$before"
  End

  It 'keeps a local-only file under a framework wildcard while refreshing its sibling'
    sed 's/Lead/Custom/' "$REPLAY_TARGET" > "$PROJECT/.cumaru/roles/custom.md"
    printf '\nChanged framework prose.\n' >> "$REPLAY_TARGET"
    git_baseline
    custom=$(cksum < "$PROJECT/.cumaru/roles/custom.md")
    When call cli update --apply
    The status should be success
    The output should include 'replace: .cumaru/roles/lead.md'
    The output should not include 'custom.md'
    The error should not include 'cumaru update:'
    The value "$(cksum < "$PROJECT/.cumaru/roles/custom.md")" should equal "$custom"
    The contents of file "$REPLAY_TARGET" should not include 'Changed framework prose.'
  End

  It 'adds a renamed canonical file and retains the old alternative path'
    git_baseline
    mv "$CUMARU_TEST_SOURCE/domains/sdlc-light/roles/lead.md" "$CUMARU_TEST_SOURCE/domains/sdlc-light/roles/reviewer.md"
    write_inventory "$CUMARU_TEST_SOURCE"
    old=$(cksum < "$REPLAY_TARGET")
    When call cli update --apply
    The status should be success
    The output should include 'add: .cumaru/roles/reviewer.md'
    The output should not include 'remove:'
    The error should not include 'cumaru update:'
    The value "$(cksum < "$REPLAY_TARGET")" should equal "$old"
    The path "$PROJECT/.cumaru/roles/reviewer.md" should be file
  End
End

Describe 'native update discipline strictness gate (issue 174)'
  BeforeEach 'replay_setup'
  AfterEach 'native_cleanup'

  # Rewrites the served verification discipline strictness.
  source_strictness() {
    file="$CUMARU_TEST_SOURCE/domains/sdlc-light/disciplines/verification.md"
    sed "s|^strictness: .*|strictness: $1|" "$file" > "$NATIVE_TMP/discipline.md"
    mv "$NATIVE_TMP/discipline.md" "$file"
  }

  It 'refuses an out-of-range source strictness before any write'
    git_baseline
    source_strictness 11/10
    before=$(snapshot)
    When call cli update --apply
    The status should equal 1
    The output should be present
    The error should include 'disciplines/verification.md'
    The error should include 'nothing was written'
    The value "$(snapshot)" should equal "$before"
  End

  It 'refreshes a valid source strictness and passes the doctor postcheck'
    git_baseline
    source_strictness 3/10
    When call cli update --apply
    The status should be success
    The output should include 'doctor checks passed'
    The error should be present
    The contents of file "$PROJECT/.cumaru/disciplines/verification.md" should include 'strictness: 3/10'
  End
End

Describe 'native source wildcard index check (issue 172)'
  BeforeEach 'replay_setup'
  AfterEach 'native_cleanup'

  It 'refuses a tagged source wildcard matching index.md before any write'
    git_baseline
    perl -0pi -e "s/^root:\n/root:\n  area:\n    '*.md': {tags: [reference]}\n/m" "$CUMARU_TEST_SOURCE/domains/sdlc-light/config.yaml"
    before=$(snapshot)
    When call cli update --apply
    The status should equal 1
    The error should include "wildcard '*.md' under '/root/area'"
    The value "$(snapshot)" should equal "$before"
  End
End

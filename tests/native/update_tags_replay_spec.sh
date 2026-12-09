Include tests/native/helpers.sh

Describe 'native process replay of tests/fixtures/update-tags through cumaru update'
  BeforeEach 'replay_setup'
  AfterEach 'native_cleanup'

  Context 'valid merges'
  Parameters
    adds-source-only-empty-tag
    avoids-identity-collision
    ignores-marker-like-prose
    merges-duplicate-source-tags
    merges-duplicate-tags
    preserves-body-types
    preserves-nested-tags
    preserves-orphan-tag
    preserves-source-scaffolds
    preserves-valid-names
  End
  It "publishes the exact expected bytes for $1"
    replay_fixture "$1"
    expected=$(replay_wrap "$REPO_ROOT/tests/fixtures/update-tags/$1/expected.md"; printf x)
    When call cli update roles/lead.md --apply
    The status should be success
    The output should include 'updated:'
    The error should include 'without a Git recovery point'
    The value "$(cat "$REPLAY_TARGET"; printf x)" should equal "$expected"
  End
  End

  Context 'rejected merges'
  Parameters
    rejects-crossing-tags 'unexpected closing tag "first" while "second" is open'
    rejects-invalid-source 'tag "canonical" was never closed'
    rejects-missing-closer 'tag "notes" was never closed'
    rejects-unclosed-with-foreign-closer 'unexpected closing tag "decisions" while "notes" is open'
  End
  It "refuses $1 and leaves every project byte unchanged"
    replay_fixture "$1"
    before=$(snapshot)
    When call cli update roles/lead.md --apply
    The status should equal 1
    The output should not include 'updated:'
    The error should include "$2"
    The value "$(snapshot)" should equal "$before"
  End
  End
End

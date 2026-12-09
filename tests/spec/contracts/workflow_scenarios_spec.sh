Include tests/spec/contracts/spec_helper.sh

Describe 'corrected workflow cross-step scenarios'
  BeforeEach 'contract_tmp_setup'
  AfterEach 'contract_tmp_cleanup'

  # Model a bounded Dev handoff followed by Lead-owned DAG reconciliation.
  assigned_task_scenario() {
    domain=$1
    project="$CONTRACT_TMP/$domain-assigned"
    plan="$project/.cumaru/plans/AAA-1234"
    intake="$project/.cumaru/intake/AAA-1234"

    mkdir -p "$plan" "$intake" "$project/unrelated"
    printf '%s\n' '# Acceptance' '' '- The system MUST preserve the request.' >"$intake/index.md"
    printf '%s\n' '# Plan' '' '## Plan / DAG' '' '| T1 | pending |' >"$plan/index.md"
    printf '%s\n' 'status: pending' '# T1' >"$plan/t1.md"
    printf '%s\n' 'unrelated sentinel' >"$project/unrelated/note.md"

    plan_before=$(cksum "$plan/index.md")
    acceptance_before=$(cksum "$intake/index.md")
    unrelated_before=$(cksum "$project/unrelated/note.md")

    sed -i.bak 's/status: pending/status: done/' "$plan/t1.md" && rm "$plan/t1.md.bak"
    printf '%s\n' '# Handoff' '' 'Acceptance evidence: passed.' >"$plan/handoff-t1.md"
    plan_after_dev=$(cksum "$plan/index.md")

    sed -i.bak 's/| T1 | pending |/| T1 | done |/' "$plan/index.md" && rm "$plan/index.md.bak"

    [ "$plan_before" = "$plan_after_dev" ] &&
      grep -Fq 'status: done' "$plan/t1.md" &&
      grep -Fq 'Acceptance evidence: passed.' "$plan/handoff-t1.md" &&
      grep -Fq '| T1 | done |' "$plan/index.md" &&
      [ "$acceptance_before" = "$(cksum "$intake/index.md")" ] &&
      [ "$unrelated_before" = "$(cksum "$project/unrelated/note.md")" ]
  }

  Context 'with a dispatched delivery-domain task'
    Parameters
      sdlc-full
      iac-basic
      qa-basic
    End

    It 'carries an assigned task through Dev evidence and Lead DAG reconciliation in $1'
      When call assigned_task_scenario "$1"
      The status should be success
      The stdout should equal ''
      The stderr should equal ''
    End
  End
End

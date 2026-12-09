Include tests/native/helpers.sh

Describe 'native doctor health matrix adapted from legacy cli/doctor_spec.sh'
  BeforeEach 'doctor_setup'
  AfterEach 'native_cleanup'

  It 'passes a healthy installation without warnings or byte changes'
    before=$(snapshot)
    When call cli doctor
    The status should be success
    The output should include 'Summary: 0 error(s), 0 warning(s)'
    The error should be blank
    The value "$(snapshot)" should equal "$before"
  End

  Context 'reported failures'
  Parameters
    'printf "\n<!-- cumaru:open -->\nbody\n" >> .cumaru/roles/lead.md' 'Balanced semantic tags' 'roles/lead.md'
    'mkdir -p .cumaru/specs/area && spec_leaf .cumaru/specs/area/leaf.md leaf' 'Navigation, summaries' 'specs/area/: missing regular index.md'
    'perl -pi -e "s/^summary: .*/summary: \"line one\\\\nline two\"/" .cumaru/roles/lead.md' 'Navigation, summaries' 'roles/lead.md'
    'summary_repeat 513' 'Navigation, summaries' 'roles/lead.md'
    'perl -ni -e "print unless /^human_revised/" .cumaru/roles/lead.md' 'Configured v9 tree contracts' 'roles/lead.md'
    'perl -ni -e "print unless /^# /" .cumaru/roles/lead.md' 'Configured v9 tree contracts' 'roles/lead.md'
  End
  It "reports $2 for $3 with status 1 and no byte changes"
    (cd "$PROJECT" && eval "$1")
    before=$(snapshot)
    When call cli doctor
    The status should equal 1
    The output should include "[error] $2"
    The output should include "$3"
    The error should be blank
    The value "$(snapshot)" should equal "$before"
  End
  End

  Context 'warning-only findings'
  Parameters
    'printf "\n<!-- cumaru:a -->\n<!-- cumaru:b -->\nx\n<!-- /cumaru:b -->\n<!-- /cumaru:a -->\n" >> .cumaru/roles/lead.md' 'Unknown and nested tags' 'roles/lead.md'
    'rm AGENTS.md' 'Agent instructions' 'instructions'
    'summary_repeat 512' '' 'Summary: 0 error(s), 0 warning(s)'
  End
  It "passes with ${2:-no} warning for $3 and no byte changes"
    (cd "$PROJECT" && eval "$1")
    before=$(snapshot)
    When call cli doctor
    The status should be success
    The output should include "$3"
    The output should include "${2:+[warn] }$2"
    The error should be blank
    The value "$(snapshot)" should equal "$before"
  End
  End

  Context 'preflight refusals'
  Parameters
    'sed -i.bak "s/^version: .*/version: 8/" .cumaru/config.yaml && rm .cumaru/config.yaml.bak' 'run cumaru migrate before doctor'
    'printf "nonsense: [\n" >> .cumaru/config.yaml' 'cumaru doctor:'
  End
  It "refuses before tree checks: $2"
    (cd "$PROJECT" && eval "$1")
    before=$(snapshot)
    When call cli doctor
    The status should equal 1
    The output should be blank
    The error should include "$2"
    The value "$(snapshot)" should equal "$before"
  End
  End

  It 'blocks on a newer main reference version after reporting every other check'
    rm -r "$PROJECT/.cumaru/.cache"
    source_config_set version 10
    lead=$(cksum < "$REPLAY_TARGET")
    When call cli doctor
    The status should equal 1
    The output should include '[error] Configuration drift'
    The output should include 'cumaru upgrade'
    The output should include 'Summary: 1 error(s)'
    The error should be blank
    The value "$(cksum < "$REPLAY_TARGET")" should equal "$lead"
  End

  It 'warns and keeps reporting when the same-version reference is newer than the schema'
    rm -r "$PROJECT/.cumaru/.cache"
    source_config_set meta '{specification_dir: specs, future: {key: true}}'
    When call cli doctor
    The status should be success
    The output should include '[warn] Configuration drift'
    The output should include 'drift was not checked'
    The output should include 'offer cumaru update config'
    The output should include 'Summary: 0 error(s)'
    The error should be blank
  End

  It 'warns and still compares when the reference cache cannot be written'
    rm -r "$PROJECT/.cumaru/.cache"
    mkdir "$PROJECT/.cumaru/.cache"
    chmod 555 "$PROJECT/.cumaru/.cache"
    When call cli doctor
    The status should be success
    The output should include 'cannot cache the drift reference'
    The output should include 'Summary: 0 error(s)'
    The path "$PROJECT/.cumaru/.cache/config-$(date -u +%F).yaml" should not be exist
    chmod 755 "$PROJECT/.cumaru/.cache"
  End

  It 'lets overlapping doctors refresh the reference concurrently'
    rm -r "$PROJECT/.cumaru/.cache"
    When call sh -c 'cd "$1" && pids=; for i in 1 2 3 4; do "$2" doctor --quiet > "out$i" 2>&1 & pids="$pids $!"; done; status=0; for pid in $pids; do wait "$pid" || status=1; done; [ "$status" = 0 ] || cat out1 out2 out3 out4 >&2; rm -f out1 out2 out3 out4; exit "$status"' sh "$PROJECT" "$CLI"
    The status should be success
    The path "$PROJECT/.cumaru/.cache/config-$(date -u +%F).yaml" should be file
  End

  It 'still fails on a real error in the installed config beside an unusable reference'
    rm -r "$PROJECT/.cumaru/.cache"
    source_config_set meta '{specification_dir: specs, future: {key: true}}'
    printf 'bogus: 1\n' >> "$PROJECT/.cumaru/config.yaml"
    When call cli doctor
    The status should equal 1
    The error should include 'bogus'
  End
End

Describe 'native workflow graph and discipline metadata adapted from legacy integration/workflow_graph_spec.sh'
  BeforeEach 'doctor_setup'
  AfterEach 'native_cleanup'

  It 'accepts a workflow whose steps name installed skills'
    printf 'workflows: {delivery: {steps: {a: {skill: cumaru-role}, b: {skill: cumaru-role, needs: [a]}}}}\n' >> "$PROJECT/.cumaru/config.yaml"
    When call cli doctor
    The status should be success
    The output should include 'Summary: 0 error(s)'
    The error should be blank
  End

  Parameters
    '{a: {skill: absent-skill}}' "workflow 'delivery', step 'a': unavailable installed skill 'absent-skill'"
    '{a: {skill: cumaru-role, needs: [b]}, b: {skill: cumaru-role, needs: [a]}}' "workflow 'delivery': dependency cycle"
    '{a: {skill: cumaru-role, needs: [a]}}' "workflow 'delivery', step 'a': invalid dependency 'a'"
    '{a: {skill: cumaru-role, needs: [zz]}}' "workflow 'delivery', step 'a': invalid dependency 'zz'"
  End
  It "refuses an invalid workflow graph before tree checks: $2"
    printf 'workflows: {delivery: {steps: %s}}\n' "$1" >> "$PROJECT/.cumaru/config.yaml"
    before=$(snapshot)
    When call cli doctor
    The status should equal 1
    The output should be blank
    The error should equal "cumaru doctor: $2"
    The value "$(snapshot)" should equal "$before"
  End

  It 'reports missing discipline strictness with its effective zero value'
    discipline=$(cd "$PROJECT/.cumaru" && ls disciplines/*.md | grep -v index.md | head -1)
    perl -ni -e 'print unless /^strictness:/' "$PROJECT/.cumaru/$discipline"
    before=$(snapshot)
    When call cli doctor
    The status should equal 1
    The output should include "$discipline: strictness must be 0/10 through 10/10; missing is invalid (effective 0/10)"
    The error should be blank
    The value "$(snapshot)" should equal "$before"
  End
End

Describe 'native touched classification adapted from legacy cli/doctor_spec.sh'
  BeforeEach 'doctor_setup'
  AfterEach 'native_cleanup'

  It 'resolves touched rows from the project root as a warning-only report'
    mkdir -p "$PROJECT/src"
    printf 'live\n' > "$PROJECT/src/live.txt"
    printf '%s\n' '' '<!-- cumaru:touched -->' '| Link | Description |' '|---|---|' \
      '| [live](src/live.txt) | modified - still present |' \
      '| [gone](src/gone.txt) | removed - intentionally absent |' \
      '| [missing](src/missing.txt) | modified - should exist |' \
      '| [knowledge](.cumaru/roles/lead.md) | knowledge does not belong here |' \
      '| [parent](../outside.txt) | parent paths do not belong here |' \
      '<!-- /cumaru:touched -->' >> "$PROJECT/.cumaru/templates/handoff.md"
    before=$(snapshot)
    When call cli doctor
    The status should be success
    The output should include '[warn] Retained file references'
    The output should include 'templates/handoff.md: touched Missing: src/missing.txt'
    The output should include 'templates/handoff.md: touched Invalid: .cumaru/roles/lead.md'
    The output should include 'templates/handoff.md: touched Invalid: ../outside.txt'
    The output should not include 'src/live.txt'
    The output should not include 'src/gone.txt'
    The value "$(snapshot)" should equal "$before"
  End
End

Describe 'native custom-domain doctor adapted from legacy cli/doctor_spec.sh'
  BeforeEach 'doctor_setup'
  AfterEach 'native_cleanup'

  It 'validates a custom domain by schema only and warns that drift was not checked'
    perl -pi -e 's/^domain: .*/domain: my-custom/' "$PROJECT/.cumaru/config.yaml"
    before=$(snapshot)
    When call cli doctor
    The status should be success
    The output should include "domain 'my-custom' reference config is unavailable from GitHub main"
    The output should include 'Summary: 0 error(s), 1 warning(s)'
    The path "$PROJECT/.cumaru/.cache/failed-$(date -u +%F)" should be file
    The value "$(rm "$PROJECT/.cumaru/.cache/failed-$(date -u +%F)"; snapshot)" should equal "$before"
  End

  It 'keeps required custom frontmatter as a doctor error'
    perl -pi -e 's/^domain: .*/domain: my-custom/' "$PROJECT/.cumaru/config.yaml"
    perl -ni -e 'print unless /^human_revised/' "$PROJECT/.cumaru/roles/lead.md"
    When call cli doctor
    The status should equal 1
    The output should include "roles/lead.md: missing required frontmatter field 'human_revised'"
  End
End

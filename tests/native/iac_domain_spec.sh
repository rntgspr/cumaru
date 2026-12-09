Include tests/native/helpers.sh

# IaC working notes live beside their topology area and stay doctor-healthy; deltas stay topology-shaped.

Describe 'native IaC topology templates'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  # Instantiates a topology area and its bootstrap working note from the shipped templates, then runs doctor.
  topology_area() {
    cli install --domain iac-basic >/dev/null 2>&1 || return
    area="$PROJECT/.cumaru/topology/network"
    mkdir -p "$area"
    cp "$PROJECT/.cumaru/templates/topology.md" "$area/index.md"
    cp "$PROJECT/.cumaru/templates/bootstrap.md" "$area/bootstrap.md"
    perl -pi -e 's/^name: .*/name: Network/; s/^summary: .*/summary: Network topology and its external interface./; s/^targets: .*/targets: [dev]/' "$area/index.md"
    perl -pi -e 's/^name: .*/name: Network discovery/; s/^summary: .*/summary: Working evidence for the network topology./; s/^targets: .*/targets: [dev]/' "$area/bootstrap.md"
    cli doctor --quiet
  }

  It 'accepts a topology area with its bootstrap working note'
    When call topology_area
    The status should equal 0
    The output should include 'Summary: 0 error(s), 0 warning(s)'
  End

  It 'keeps bootstrap and delta templates topology-shaped'
    bootstrap="$REPO_ROOT/domains/iac-basic/templates/bootstrap.md"
    delta="$REPO_ROOT/domains/iac-basic/templates/delta-draft.md"
    The contents of file "$bootstrap" should include 'following `templates/topology.md`'
    The contents of file "$bootstrap" should include '## Dependencies (apply order)'
    The contents of file "$delta" should include '### Added topology facts'
    The value "$(grep -Ec '^#{2,} .*Requirements' "$delta")" should equal 0
  End
End

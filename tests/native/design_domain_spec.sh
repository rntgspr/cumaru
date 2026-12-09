Include tests/native/helpers.sh

# A Design as Code bootstrap note authored at its concern destination is navigable and doctor-healthy.

Describe 'native Design as Code authored artifacts'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  # Instantiates a spec concern and its bootstrap note from the shipped templates, then lists and validates them.
  bootstrap_note() {
    cli install --domain design-as-code >/dev/null 2>&1 || return
    area="$PROJECT/.cumaru/specs/checkout"
    mkdir -p "$area"
    cp "$PROJECT/.cumaru/templates/spec.md" "$area/index.md"
    cp "$PROJECT/.cumaru/templates/bootstrap.md" "$area/bootstrap.md"
    perl -pi -e 's/^name: .*/name: Checkout/' "$area/index.md"
    perl -pi -e 's/^name: .*/name: Checkout discovery/; s/^targets: .*/targets: [meta]/' "$area/bootstrap.md"
    cli tree specs/checkout --deep || return
    cli doctor --quiet
  }

  It 'accepts an authored bootstrap note at the concern destination'
    When call bootstrap_note
    The status should equal 0
    The output should include 'specs/checkout/bootstrap.md	Working discovery notes for a design area inferred from existing evidence.'
    The output should include 'Summary: 0 error(s), 0 warning(s)'
  End
End

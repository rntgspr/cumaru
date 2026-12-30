Include tests/native/helpers.sh

Describe 'OpenCode V2 adopter integration'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  It 'reuses a JSONC config and warns about shared skills without changing them'
    mkdir -p "$PROJECT/.opencode" "$PROJECT/.agents/skills/cumaru-role"
    printf 'shared copy\n' > "$PROJECT/.agents/skills/cumaru-role/SKILL.md"
    printf '{\n  // keep this comment\n  "instructions": ["adopter.md",],\n}\n' > "$PROJECT/.opencode/opencode.jsonc"
    printf '{"username":"adopter"}\n' > "$PROJECT/opencode.json"
    cli install agent opencode --domain sdlc-light >/dev/null || return
    When call cli update agent opencode --skills --apply
    The path "$PROJECT/.opencode/plugins/cumaru-context/index.js" should be file
    The path "$PROJECT/.opencode/skills/cumaru-role/SKILL.md" should be file
    The contents of file "$PROJECT/.opencode/opencode.jsonc" should include '.cumaru/index.md'
    The contents of file "$PROJECT/opencode.json" should equal '{"username":"adopter"}'
    The status should be success
    The output should include 'up to date'
    The error should include '.agents/skills/cumaru-role/'
    The contents of file "$PROJECT/.agents/skills/cumaru-role/SKILL.md" should equal 'shared copy'
  End

  It 'clears its generated plugin and entries without rewriting the rest of the JSONC'
    mkdir -p "$PROJECT/.opencode" "$PROJECT/.agents/skills/cumaru-role"
    printf 'shared copy\n' > "$PROJECT/.agents/skills/cumaru-role/SKILL.md"
    printf '{\n  // keep this comment\n  "instructions": ["adopter.md",],\n}\n' > "$PROJECT/.opencode/opencode.jsonc"
    cli install agent opencode --domain sdlc-light >/dev/null || return
    When call cli update agent opencode --clear
    The status should be success
    The error should include 'non-Git project'
    The output should include 'remove: .opencode/plugins/cumaru-context/index.js'
    The contents of file "$PROJECT/.opencode/opencode.jsonc" should include '// keep this comment'
    The contents of file "$PROJECT/.opencode/opencode.jsonc" should include '"adopter.md"'
    The contents of file "$PROJECT/.opencode/opencode.jsonc" should not include '.cumaru/'
    The path "$PROJECT/.opencode/plugins/cumaru-context/index.js" should not be exist
    The path "$PROJECT/.opencode/skills/cumaru-role/SKILL.md" should not be exist
    The contents of file "$PROJECT/.agents/skills/cumaru-role/SKILL.md" should equal 'shared copy'
  End

  It 'validates discipline paths in preview without reading their bodies'
    cli install agent opencode --domain sdlc-light >/dev/null || return
    printf '\377' > "$PROJECT/.cumaru/disciplines/introspect.md"
    When call cli update agent opencode
    The status should be success
    The output should include 'preview: 0 change(s)'
  End

  It 'rejects a symlinked discipline before publishing adapter changes'
    cli install agent opencode --domain sdlc-light >/dev/null || return
    ln -s introspect.md "$PROJECT/.cumaru/disciplines/local.md"
    before=$(snapshot)
    When call cli update agent opencode --apply
    The status should equal 1
    The output should not include 'updated:'
    The error should include 'disciplines/local.md must be a regular file'
    The value "$(snapshot)" should equal "$before"
  End

  It 'preserves JSONC and unrelated instructions on uninstall'
    printf '{\n  // keep me\n  "instructions": ["adopter.md", ".cumaru/disciplines/*.md",],\n}\n' > "$PROJECT/opencode.jsonc"
    cli install agent opencode --domain sdlc-light >/dev/null || return
    When call cli uninstall --yes
    The status should be success
    The output should include 'uninstalled'
    The contents of file "$PROJECT/opencode.jsonc" should include '// keep me'
    The contents of file "$PROJECT/opencode.jsonc" should include '"adopter.md"'
    The contents of file "$PROJECT/opencode.jsonc" should not include '.cumaru/'
    The path "$PROJECT/.opencode/opencode.json" should not be exist
    The path "$PROJECT/.opencode/plugins/cumaru-context/index.js" should not be exist
  End

  It 'refuses refresh when two configs own Cumaru instructions'
    cli install agent opencode --domain sdlc-light >/dev/null || return
    printf '{"instructions":[".cumaru/disciplines/*.md"]}\n' > "$PROJECT/opencode.json"
    before=$(snapshot)
    When call cli update agent opencode --apply
    The status should equal 1
    The output should not include 'updated:'
    The error should include 'conflicting OpenCode configs with Cumaru instructions: .opencode/opencode.json, opencode.json'
    The value "$(snapshot)" should equal "$before"
  End
End

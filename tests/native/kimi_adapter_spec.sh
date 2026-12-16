Include tests/native/helpers.sh

# Seeds an isolated user-level Kimi config with adopter-owned settings and one custom hook.
kimi_config_setup() {
  export KIMI_CODE_HOME="$NATIVE_TMP/kimi-home"
  mkdir -p "$KIMI_CODE_HOME"
  cat > "$KIMI_CODE_HOME/config.toml" <<'EOF'
# adopter preference
default_model = "kimi-code/k3"

[[hooks]]
event = "Notification"
matcher = "task\\.completed"
command = "terminal-notifier -message done"
EOF
}

# Counts registered user-level Kimi hook tables.
hook_count() { grep -c '^\[\[hooks\]\]' "$KIMI_CODE_HOME/config.toml"; }

# Installs the Kimi adapter from the closed source stub.
kimi_install() { cli install agent kimi --domain sdlc-light >/dev/null; }

Describe 'native Kimi Code CLI adapter (issue 186)'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  It 'installs project surfaces in .kimi-code and merges user-wide hooks without touching root AGENTS.md'
    kimi_config_setup
    printf '# Root adopter rules\n' > "$PROJECT/AGENTS.md"
    When call cli install agent kimi --domain sdlc-light
    The status should be success
    The output should include 'Installed'
    The error should be blank
    The path "$PROJECT/.kimi-code/skills/cumaru-role/SKILL.md" should be file
    The path "$PROJECT/.kimi-code/cumaru-adapter" should be file
    The contents of file "$PROJECT/.kimi-code/AGENTS.md" should include '<!-- BEGIN CUMARU-HOOK created -->'
    The contents of file "$PROJECT/AGENTS.md" should equal '# Root adopter rules'
    The value "$(hook_count)" should equal 4
    The contents of file "$KIMI_CODE_HOME/config.toml" should include '# adopter preference'
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'terminal-notifier -message done'
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'cumaru hooks session --kimi'
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'cumaru hooks prompt --kimi'
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'cumaru hooks pretool --kimi'
  End

  It 'defaults to HOME/.kimi-code/config.toml when KIMI_CODE_HOME is unset'
    unset KIMI_CODE_HOME
    When call kimi_install
    The status should be success
    The path "$HOME/.kimi-code/config.toml" should be file
    The contents of file "$HOME/.kimi-code/config.toml" should include 'cumaru hooks session --kimi'
  End

  It 'accepts an empty inline hooks array in the user Kimi config'
    export KIMI_CODE_HOME="$NATIVE_TMP/kimi-home"
    mkdir -p "$KIMI_CODE_HOME"
    printf 'default_model = "k3"\nhooks = []\n' > "$KIMI_CODE_HOME/config.toml"
    When call cli install agent kimi --domain sdlc-light
    The status should be success
    The output should include 'Installed'
    The value "$(hook_count)" should equal 3
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'cumaru hooks session --kimi'
  End

  It 'accepts and preserves a non-empty inline hooks array in the user Kimi config'
    export KIMI_CODE_HOME="$NATIVE_TMP/kimi-home"
    mkdir -p "$KIMI_CODE_HOME"
    printf 'hooks = [{ event = "Notification", command = "echo hello" }]\n' > "$KIMI_CODE_HOME/config.toml"
    When call cli install agent kimi --domain sdlc-light
    The status should be success
    The output should include 'Installed'
    The value "$(hook_count)" should equal 4
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'command = "echo hello"'
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'cumaru hooks session --kimi'
  End

  It 'previews Kimi adapter changes without mutating project or user config'
    kimi_config_setup
    kimi_install
    before=$(snapshot)
    config_before=$(cat "$KIMI_CODE_HOME/config.toml")
    When call cli update agent kimi
    The status should be success
    The output should include 'preview:'
    The value "$(snapshot)" should equal "$before"
    The contents of file "$KIMI_CODE_HOME/config.toml" should equal "$config_before"
  End

  It 'keeps repeated Kimi apply byte-idempotent with one hook set'
    kimi_config_setup
    kimi_install
    cli update agent kimi --apply >/dev/null 2>&1
    first=$(snapshot)
    first_config=$(cat "$KIMI_CODE_HOME/config.toml")
    When call cli update agent kimi --apply
    The status should be success
    The output should include 'up to date'
    The error should include 'no enabled encoder'
    The value "$(snapshot)" should equal "$first"
    The contents of file "$KIMI_CODE_HOME/config.toml" should equal "$first_config"
    The value "$(hook_count)" should equal 4
  End

  It 'gates Kimi session and prompt payloads to projects carrying the Kimi adapter marker'
    kimi_config_setup
    kimi_install
    (cd "$PROJECT" && "$CLI" hooks prompt --kimi) > "$NATIVE_TMP/marked.out"
    The contents of file "$NATIVE_TMP/marked.out" should include '"hookSpecificOutput"'
    The contents of file "$NATIVE_TMP/marked.out" should include '"hookEventName":"UserPromptSubmit"'
    (cd "$PROJECT" && "$CLI" hooks session --kimi) > "$NATIVE_TMP/session.out"
    The contents of file "$NATIVE_TMP/session.out" should include '"hookEventName":"SessionStart"'

    mkdir -p "$NATIVE_TMP/plain"
    (cd "$NATIVE_TMP/plain" && "$CLI" hooks prompt --kimi) > "$NATIVE_TMP/plain.out"
    The path "$NATIVE_TMP/plain.out" should be empty file

    mkdir -p "$NATIVE_TMP/codex-project"
    (cd "$NATIVE_TMP/codex-project" && "$CLI" install agent codex --domain sdlc-light >/dev/null)
    (cd "$NATIVE_TMP/codex-project" && "$CLI" hooks prompt --kimi) > "$NATIVE_TMP/codex.out"
    The path "$NATIVE_TMP/codex.out" should be empty file
  End

  It 'denies whole-file Cumaru Markdown reads from marked Kimi PreToolUse payloads'
    kimi_config_setup
    kimi_install
    payload='{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"cat .cumaru/index.md"}}'
    When call bash -c "printf '%s' '$payload' | (cd '$PROJECT' && '$CLI' hooks pretool --kimi)"
    The status should be success
    The output should include '"permissionDecision":"deny"'
    The output should include 'cumaru map index.md'
  End

  It 'passes Kimi PreToolUse through silently in an unmarked Codex project'
    kimi_config_setup
    mkdir -p "$NATIVE_TMP/codex-project"
    (cd "$NATIVE_TMP/codex-project" && "$CLI" install agent codex --domain sdlc-light >/dev/null)
    payload='{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"cat .cumaru/index.md"}}'
    When call bash -c "printf '%s' '$payload' | (cd '$NATIVE_TMP/codex-project' && '$CLI' hooks pretool --kimi)"
    The status should be success
    The output should be blank
  End

  It 'does not touch global Kimi hooks when uninstalling an unmarked Codex project'
    kimi_config_setup
    mkdir -p "$NATIVE_TMP/kimi-project"
    (cd "$NATIVE_TMP/kimi-project" && "$CLI" install agent kimi --domain sdlc-light >/dev/null)
    cli install agent codex --domain sdlc-light >/dev/null
    config_before=$(cat "$KIMI_CODE_HOME/config.toml")
    When call cli uninstall --yes
    The status should be success
    The output should include 'uninstalled'
    The contents of file "$KIMI_CODE_HOME/config.toml" should equal "$config_before"
    The path "$NATIVE_TMP/kimi-project/.kimi-code/cumaru-adapter" should be file
  End

  It 'ignores malformed global Kimi TOML when uninstalling an unmarked Codex project'
    export KIMI_CODE_HOME="$NATIVE_TMP/kimi-home"
    mkdir -p "$KIMI_CODE_HOME"
    printf 'hooks = "not-an-array"\n' > "$KIMI_CODE_HOME/config.toml"
    cli install agent codex --domain sdlc-light >/dev/null
    When call cli uninstall --yes
    The status should be success
    The output should include 'uninstalled'
    The contents of file "$KIMI_CODE_HOME/config.toml" should equal 'hooks = "not-an-array"'
  End

  It 'keeps Codex AGENTS.md and hooks intact when clearing coexisting Kimi'
    kimi_config_setup
    cli install agent codex --domain sdlc-light >/dev/null
    cli update agent kimi --apply >/dev/null 2>&1
    When call cli update agent kimi --clear
    The status should be success
    The output should include 'updated:'
    The error should include 'left root AGENTS.md untouched'
    The contents of file "$PROJECT/AGENTS.md" should include 'CUMARU-HOOK'
    The contents of file "$PROJECT/.codex/hooks.json" should include 'cumaru hooks session'
    The contents of file "$PROJECT/.kimi-code/AGENTS.md" should not include 'CUMARU-HOOK'
    The path "$PROJECT/.kimi-code/cumaru-adapter" should not be exist
  End

  It 'clears only Kimi-owned surfaces and preserves unrelated user Kimi config'
    kimi_config_setup
    mkdir -p "$PROJECT/.kimi-code"
    printf '# Adopter rules\n' > "$PROJECT/.kimi-code/AGENTS.md"
    kimi_install
    When call cli update agent kimi --clear
    The status should be success
    The output should include 'remove:'
    The error should include 'without a Git recovery point'
    The path "$PROJECT/.kimi-code/cumaru-adapter" should not be exist
    The path "$PROJECT/.kimi-code/skills/cumaru-role/SKILL.md" should not be exist
    The contents of file "$PROJECT/.kimi-code/AGENTS.md" should include '# Adopter rules'
    The contents of file "$PROJECT/.kimi-code/AGENTS.md" should not include 'CUMARU-HOOK'
    The value "$(hook_count)" should equal 4
    The contents of file "$KIMI_CODE_HOME/config.toml" should include '# adopter preference'
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'terminal-notifier -message done'
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'cumaru hooks session --kimi'
  End

  It 'uninstalls project artifacts while retaining shared global Kimi hooks'
    kimi_config_setup
    printf 'keep\n' > "$PROJECT/notes.txt"
    kimi_install
    When call cli uninstall --yes
    The status should be success
    The output should include 'uninstalled'
    The path "$PROJECT/.cumaru" should not be exist
    The path "$PROJECT/.kimi-code/cumaru-adapter" should not be exist
    The path "$PROJECT/.kimi-code/AGENTS.md" should not be exist
    The path "$PROJECT/notes.txt" should be file
    The value "$(hook_count)" should equal 4
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'terminal-notifier -message done'
    The contents of file "$KIMI_CODE_HOME/config.toml" should include 'cumaru hooks session --kimi'
  End

  It 'keeps hooks active in a second Kimi project after uninstalling the first'
    kimi_config_setup
    mkdir -p "$NATIVE_TMP/second-kimi"
    (cd "$NATIVE_TMP/second-kimi" && "$CLI" install agent kimi --domain sdlc-light >/dev/null)
    kimi_install
    When call cli uninstall --yes
    The status should be success
    The output should include 'uninstalled'
    The value "$(hook_count)" should equal 4
    The contents of file "$NATIVE_TMP/second-kimi/.kimi-code/cumaru-adapter" should include 'root = .cumaru'
    (cd "$NATIVE_TMP/second-kimi" && "$CLI" hooks prompt --kimi) > "$NATIVE_TMP/second.out"
    The contents of file "$NATIVE_TMP/second.out" should include 'Cumaru kernel'
  End

  It 'keeps per-project CUMARU_ROOT isolated across multiple Kimi projects'
    kimi_config_setup
    mkdir -p "$NATIVE_TMP/custom-root"
    kimi_install
    (cd "$NATIVE_TMP/custom-root" && CUMARU_ROOT=.other "$CLI" install agent kimi --domain sdlc-light >/dev/null)
    ! grep -q 'CUMARU_ROOT=' "$KIMI_CODE_HOME/config.toml"
    grep -q 'root = .other' "$NATIVE_TMP/custom-root/.kimi-code/cumaru-adapter"
    When call bash -c "(cd '$PROJECT' && '$CLI' hooks prompt --kimi) > '$NATIVE_TMP/default.out' && (cd '$NATIVE_TMP/custom-root' && '$CLI' hooks prompt --kimi) > '$NATIVE_TMP/custom.out'"
    The contents of file "$NATIVE_TMP/default.out" should include '.cumaru/disciplines/'
    The contents of file "$NATIVE_TMP/custom.out" should include '.other/disciplines/'
  End

  It 'resolves the project marker and tree when invoked from a nested subdirectory'
    kimi_config_setup
    mkdir -p "$PROJECT/src/deep"
    kimi_install
    When call bash -c "cd '$PROJECT/src/deep' && '$CLI' hooks prompt --kimi"
    The status should be success
    The output should include 'Cumaru kernel'
    The output should include '.cumaru/disciplines/'
  End

  It 'omits the untouched AGENTS.md note when uninstall also strips Codex instructions'
    kimi_config_setup
    printf '# Adopter root rules\n' > "$PROJECT/AGENTS.md"
    cli install agent codex --domain sdlc-light >/dev/null
    cli update agent kimi --apply >/dev/null 2>&1
    When call cli uninstall --yes
    The status should be success
    The output should include 'uninstalled'
    The error should not include 'left root AGENTS.md untouched'
    The contents of file "$PROJECT/AGENTS.md" should include '# Adopter root rules'
    The contents of file "$PROJECT/AGENTS.md" should not include 'CUMARU-HOOK'
  End

  It 'rejects malformed user Kimi TOML before any project write'
    export KIMI_CODE_HOME="$NATIVE_TMP/kimi-home"
    mkdir -p "$KIMI_CODE_HOME"
    printf 'hooks = "not-an-array"\n' > "$KIMI_CODE_HOME/config.toml"
    before=$(snapshot)
    When call cli install agent kimi --domain sdlc-light
    The status should equal 1
    The output should not include 'Installed'
    The error should include 'config.toml'
    The path "$PROJECT/.cumaru" should not be exist
    The value "$(snapshot)" should equal "$before"
  End
End

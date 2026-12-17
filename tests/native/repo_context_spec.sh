Include tests/native/helpers.sh

# The shared loader (.agents/scripts/load-context.sh) emits the
# durable-memory startup set deterministically and atomically; only its emitted text is tested here.

# Builds a disposable Git repository holding the loader and a small startup set.
loader_setup() {
  native_setup
  REPO="$NATIVE_TMP/repo"
  mkdir -p "$REPO/.agents/scripts" "$REPO/.codex/hooks" "$REPO/.claude/hooks" "$REPO/durable-memory/disciplines" "$REPO/durable-memory/specs" "$REPO/nested/deeper"
  cp "$REPO_ROOT/.agents/scripts/load-context.sh" "$REPO/.agents/scripts/"
  cp -P "$REPO_ROOT/.codex/hooks/load-context.sh" "$REPO/.codex/hooks/"
  cp -P "$REPO_ROOT/.claude/hooks/load-context.sh" "$REPO/.claude/hooks/"
  printf '# Index\n' > "$REPO/durable-memory/index.md"
  printf '# Advisor\n' > "$REPO/durable-memory/advisor_mode.md"
  for name in b_rule a_rule Z_rule; do
    printf -- '---\ndescription: "Rule %s"\n---\n# %s\n' "$name" "$name" > "$REPO/durable-memory/disciplines/$name.md"
  done
  printf '# On demand\n' > "$REPO/durable-memory/specs/history.md"
  git -C "$REPO" init -q
}

# Runs the loader from a directory inside the fixture repository.
load() { (cd "$REPO/$1" && /bin/bash "$REPO/.codex/hooks/load-context.sh" "$2"); }

# Lists the BEGIN delimiters in emission order.
order() { load . session | sed -n 's/^--- BEGIN \(.*\) ---$/\1/p'; }

Describe 'repository context loader'
  BeforeEach 'loader_setup'
  AfterEach 'native_cleanup'

  It 'emits index, advisor, then disciplines in C order, once each, without on-demand files'
    When call order
    The output should equal "durable-memory/index.md
durable-memory/advisor_mode.md
durable-memory/disciplines/Z_rule.md
durable-memory/disciplines/a_rule.md
durable-memory/disciplines/b_rule.md"
  End

  It 'reports the file and byte totals in its header'
    When call load . session
    The line 1 of output should start with 'Cumaru repository startup set: 5 files, '
    The output should not include 'On demand'
  End

  It 'emits identical text from the root, a nested directory, and the Claude link'
    same() {
      root=$(load . session) && nested=$(load nested/deeper session) &&
        wrapped=$(cd "$REPO/nested" && /bin/bash "$REPO/.claude/hooks/load-context.sh" session) &&
        test "$root" = "$nested" && test "$root" = "$wrapped"
    }
    When call same
    The status should equal 0
  End

  It 'emits no body when the set exceeds the budget'
    head -c 40000 /dev/zero | tr '\0' x > "$REPO/durable-memory/disciplines/huge.md"
    When call load . session
    The status should equal 0
    The output should start with 'cumaru context loader: mandatory set is '
    The output should include 'over the 32768-byte budget; no context emitted'
    The output should not include 'BEGIN'
  End

  It 'emits no body when a mandatory file is missing'
    rm "$REPO/durable-memory/advisor_mode.md"
    When call load . session
    The output should include 'missing mandatory file durable-memory/advisor_mode.md; no context emitted'
    The output should not include 'BEGIN'
  End

  It 'builds the prompt digest from discipline descriptions in C order'
    When call load nested prompt
    The line 2 of output should equal '- Rule Z_rule (durable-memory/disciplines/Z_rule.md)'
    The line 4 of output should equal '- Rule b_rule (durable-memory/disciplines/b_rule.md)'
  End
End

Describe 'repository context loader adapter parity'
  BeforeEach 'loader_setup'
  AfterEach 'native_cleanup'

  Parameters
    session
    prompt
  End

  # Writes each entry point's raw stdout to a file and compares bytes; both are plain stdout, so nothing is normalized.
  parity() {
    (cd "$REPO" && /bin/bash .codex/hooks/load-context.sh "$1") > "$NATIVE_TMP/codex.out" || return
    (cd "$REPO" && /bin/bash .claude/hooks/load-context.sh "$1") > "$NATIVE_TMP/claude.out" || return
    test -s "$NATIVE_TMP/codex.out" && cmp "$NATIVE_TMP/codex.out" "$NATIVE_TMP/claude.out"
  }

  It "emits byte-identical $1 payloads from the Codex and Claude entry points"
    When call parity "$1"
    The status should equal 0
    The output should be blank
  End
End

Include tests/native/helpers.sh

# Installs sdlc-light, whose shipped config declares meta.context, and adds one uncovered adopter file.
context_setup() {
  native_setup
  cli install agent codex --domain sdlc-light >/dev/null 2>&1 || return
  cli doctor >/dev/null 2>&1
  mkdir -p "$PROJECT/.cumaru/reviews"
  printf '# Review\n\nEgg recipes describe cooking eggs in butter.\n' > "$PROJECT/.cumaru/reviews/a.md"
}

# Breaks the installed config with one unknown top-level key.
break_config() { printf 'bogus: 1\n' >> "$PROJECT/.cumaru/config.yaml"; }

# Seeds both scope caches so a reset has something to remove.
seed_cache() {
  mkdir -p "$PROJECT/.cumaru/.cache/context/source" "$PROJECT/.cumaru/.cache/context/adopter"
  printf 'stale\n' > "$PROJECT/.cumaru/.cache/context/source/vectors"
  printf 'stale\n' > "$PROJECT/.cumaru/.cache/context/adopter/vectors"
}

Describe 'native cumaru context agent and --cli modes (issues 167-169)'
  BeforeEach 'context_setup'
  AfterEach 'native_cleanup'

  It 'ranks silently by default'
    When call cli context 'workflow roles'
    The status should be success
    The output should be present
    The error should be blank
  End

  It 'prints notices on stderr with --cli and keeps stdout to result rows'
    When call cli context 'workflow roles' --cli
    The status should be success
    The output should not include 'cumaru context:'
    The error should include 'backend=lightweight'
  End

  It 'fails silently on an invalid config with no rows'
    break_config
    When call cli context 'workflow roles'
    The status should equal 1
    The output should be blank
    The error should be blank
  End

  It 'shows the captured config error with --cli and the same status'
    break_config
    When call cli context 'workflow roles' --cli
    The status should equal 1
    The output should be blank
    The error should include 'bogus'
  End

  It 'names Markdown outside meta.context only with --cli'
    When call cli context 'egg recipes' --cli
    The status should be success
    The output should not include 'reviews/a.md'
    The error should include 'outside meta.context.framework and meta.context.adopter'
    The error should include 'reviews/a.md'
  End

  It 'resets only the requested scope without an encoder'
    seed_cache
    When call cli context --reset --scope source
    The status should be success
    The path "$PROJECT/.cumaru/.cache/context/source" should not be exist
    The path "$PROJECT/.cumaru/.cache/context/adopter/vectors" should be file
  End

  It 'resets the whole context cache without an encoder'
    seed_cache
    When call cli context --reset --cli
    The status should be success
    The error should include 'nothing to cache'
    The path "$PROJECT/.cumaru/.cache/context" should not be exist
  End
End

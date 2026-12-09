Include tests/native/helpers.sh

# Public catalogs and the kernel command map must match the native binary, and kernel mirrors must converge.

# Lists the binary's public commands from its own help, excluding the internal hook payload command.
native_commands() {
  "$CLI" --help | sed -n '/^Commands:/,/^$/p' | sed -nE 's/^  ([a-z][a-z-]*) .*/\1/p' | grep -v '^hooks$' | LC_ALL=C sort
}

# Prints every catalog entry missing from README, docs/install.md, or the kernel command map.
catalog_gaps() {
  for command in $(native_commands); do
    grep -q "^| \`cumaru $command[\` ]" "$REPO_ROOT/README.md" || printf 'README command: %s\n' "$command"
    grep -q "^| \`cumaru $command\` |" "$REPO_ROOT/domains/__base/index.md" || printf 'kernel command: %s\n' "$command"
  done

  for path in "$REPO_ROOT"/domains/*; do
    domain=$(basename "$path")
    [ "$domain" = __base ] && domain=base
    grep -q "\`$domain\`" "$REPO_ROOT/README.md" || printf 'README domain: %s\n' "$domain"
    grep -q "\`$domain\`" "$REPO_ROOT/docs/install.md" || printf 'install domain: %s\n' "$domain"
  done

  for skill_path in "$REPO_ROOT"/skills/*/SKILL.md "$REPO_ROOT"/domains/*/skills/*/SKILL.md; do
    skill=$(basename "$(dirname "$skill_path")")
    grep -q "\`$skill\`" "$REPO_ROOT/docs/install.md" || printf 'install skill: %s\n' "$skill"
  done

  for command_path in "$REPO_ROOT"/domains/*/commands/cumaru/*.md; do
    launcher=$(basename "$command_path" .md)
    grep -q "/cumaru:$launcher" "$REPO_ROOT/docs/install.md" || printf 'install launcher: %s\n' "$launcher"
  done
}

# Runs every public help route; clap prints `upgrade --help` without replacing the binary.
help_routes() {
  for command in $(native_commands); do
    [ "$command" = help ] && continue
    "$CLI" "$command" --help >/dev/null || return
  done
  "$CLI" help >/dev/null && "$CLI" help domains >/dev/null
}

Describe 'native public catalog correspondence'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  It 'catalogs every binary command, domain, skill, and launcher'
    When call catalog_gaps
    The status should equal 0
    The output should be blank
  End

  It 'keeps retired commands out and the destructive upgrade out of discovery'
    The contents of file "$REPO_ROOT/README.md" should not include '| `cumaru domains` |'
    The contents of file "$REPO_ROOT/README.md" should not include '| `cumaru intake` |'
    The contents of file "$REPO_ROOT/domains/__base/index.md" should include 'never for discovery or project update'
  End

  It 'answers every help route without touching the binary'
    before=$(cksum "$CLI")
    When call help_routes
    The status should equal 0
    The error should be blank
    The value "$(cksum "$CLI")" should equal "$before"
  End
End

Describe 'native kernel mirror synchronization'
  sync_setup() {
    native_setup
    mkdir -p "$NATIVE_TMP/repo/scripts"
    cp "$REPO_ROOT/scripts/sync-domain-kernel.sh" "$NATIVE_TMP/repo/scripts/"
    cp -R "$REPO_ROOT/domains" "$NATIVE_TMP/repo/domains"
    SYNC_SCRIPT="$NATIVE_TMP/repo/scripts/sync-domain-kernel.sh"
  }

  BeforeEach 'sync_setup'
  AfterEach 'native_cleanup'

  It 'reports a divergent mirror without modifying it'
    target="$NATIVE_TMP/repo/domains/sdlc-full/index.md"
    printf '\ndrift\n' >> "$target"
    before=$(cksum "$target")
    When call bash "$SYNC_SCRIPT" --check
    The status should be failure
    The output should include 'divergent: domains/sdlc-full/index.md'
    The value "$(cksum "$target")" should equal "$before"
  End

  # Applies once to repair drift, then proves a second apply and a check are no-ops.
  converge() {
    printf '\ndrift\n' >> "$NATIVE_TMP/repo/domains/sdlc-full/skills/cumaru-doctor/SKILL.md"
    bash "$SYNC_SCRIPT" --apply >/dev/null || return
    second=$(bash "$SYNC_SCRIPT" --apply) || return
    case $second in *synced:*) return 1 ;; esac
    bash "$SYNC_SCRIPT" --check
  }

  It 'restores mirrors in one apply and preserves domain-owned artifacts'
    owned="$NATIVE_TMP/repo/domains/sdlc-full/skills/cumaru-install/SKILL.md"
    before=$(cksum "$owned")
    When call converge
    The status should be success
    The output should include 'Universal domain artifacts are synchronized.'
    The value "$(cksum "$owned")" should equal "$before"
    The value "$(cmp -s "$NATIVE_TMP/repo/domains/__base/skills/cumaru-doctor/SKILL.md" "$NATIVE_TMP/repo/domains/sdlc-full/skills/cumaru-doctor/SKILL.md"; printf '%s' $?)" should equal 0
  End
End

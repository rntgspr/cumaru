# Runs the real binary in a private project with an isolated home and closed source stub.
native_setup() {
  NATIVE_TMP=$(mktemp -d "${TMPDIR:-/tmp}/cumaru-native.XXXXXX")
  NATIVE_TMP=$(cd "$NATIVE_TMP" && pwd -P)
  PROJECT="$NATIVE_TMP/project"
  FS_PROJECT="$PROJECT"
  mkdir -p "$PROJECT" "$NATIVE_TMP/home" "$NATIVE_TMP/bin"
  export HOME="$NATIVE_TMP/home" CUMARU_TEST_SOURCE="$REPO_ROOT" CUMARU_TEST_REQUESTS="$NATIVE_TMP/requests"
  export PATH="$NATIVE_TMP/bin:$PATH"
  cp "$REPO_ROOT/tests/native/curl-stub.sh" "$NATIVE_TMP/bin/curl"
  chmod +x "$NATIVE_TMP/bin/curl"
  : > "$CUMARU_TEST_REQUESTS"
  write_inventory "$REPO_ROOT"
  export CUMARU_TEST_INVENTORY="$NATIVE_TMP/inventory.json"
}

# Serves the closed main tree listing for every file currently under one source root.
write_inventory() {
  {
    printf '{"truncated":false,"tree":['
    separator=''
    while IFS= read -r path; do
      printf '%s{"path":"%s","type":"blob","mode":"100644"}' "$separator" "$path"
      separator=,
    done < <(cd "$1" && find domains skills models -type f | LC_ALL=C sort)
    printf ']}'
  } > "$NATIVE_TMP/inventory.json"
}

# Removes only the fixture directory allocated by this example.
native_cleanup() { rm -rf "$NATIVE_TMP"; }

# Invokes a compiled executable, never the retired Bash entry point.
cli() { (cd "$PROJECT" && "$CLI" "$@"); }

# Keeps the legacy fs scenario calling convention while executing the native binary.
cli_in() {
  fixture=$1
  shift
  (cd "$fixture" && "$CLI" "$@")
}

# Records every regular project file and directory without following symlinks.
snapshot() {
  (cd "$PROJECT" && find . -print | LC_ALL=C sort && find . -type f -exec cksum {} \; | LC_ALL=C sort)
}

# Supplies complete fixture preservation evidence for reused legacy fs cases.
fs_snapshot() { snapshot; }

# Copies the legacy fs fixture into the isolated project.
fs_setup() {
  native_setup
  cp -R "$REPO_ROOT/tests/fixtures/fs/.cumaru" "$PROJECT/.cumaru"
}

# Creates navigation metadata matching the legacy tree summary probes.
write_md() {
  mkdir -p "$(dirname "$1")"
  printf '%s\n' '---' 'human_revised: false' "summary: '$2'" '---' '# Fixture' > "$1"
}

# Installs one adapter from the closed source stub, retaining adopter instruction text.
installed_setup() {
  native_setup
  printf '# Adopter instructions\n\nKeep this policy.\n' > "$PROJECT/AGENTS.md"
  cli install agent codex --domain sdlc-light >/dev/null
}

# Verifies confirmed uninstall preserves a non-managed project file.
uninstall_and_read() {
  cli uninstall --yes >/dev/null || return
  test ! -e "$PROJECT/.cumaru" || return 1
  cat "$PROJECT/notes.txt"
}

# Exercises both read-only reconciliation surfaces in one fixture snapshot.
preview_both() { cli update && cli update config; }

# Creates a disposable Git baseline for actual recovery checks.
git_baseline() {
  (cd "$PROJECT" && git init -q && git add . && git -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm 'Fixture baseline')
}

# Requires two adapter refreshes to produce identical managed bytes.
refresh_twice() {
  cli update agent codex --apply || return
  first=$(snapshot)
  cli update agent codex --apply || return
  test "$(snapshot)" = "$first"
}

# Builds the legacy navigation shape without requiring a domain config.
tree_setup() {
  native_setup
  write_md "$PROJECT/.cumaru/index.md" 'Root navigation context for focused tree command tests.'
  write_md "$PROJECT/.cumaru/alpha.md" 'Alpha behavior provides stable selection context.'
  write_md "$PROJECT/.cumaru/zeta.md" 'Zeta behavior provides stable selection context.'
  write_md "$PROJECT/.cumaru/area/index.md" 'Area contracts group related behavior for navigation.'
  write_md "$PROJECT/.cumaru/area/leaf.md" 'Area leaf behavior is available after explicit selection.'
  write_md "$PROJECT/.cumaru/.hidden.md" 'Hidden files are deliberately excluded from navigation.'
  mkdir -p "$PROJECT/.cumaru/unindexed"
}

# Installs sdlc-light from a private source copy so a framework file can carry a tag fixture.
replay_setup() {
  native_setup
  mkdir -p "$NATIVE_TMP/source"
  cp -R "$REPO_ROOT/domains" "$REPO_ROOT/skills" "$REPO_ROOT/models" "$NATIVE_TMP/source/"
  export CUMARU_TEST_SOURCE="$NATIVE_TMP/source"
  cli install agent codex --domain sdlc-light >/dev/null 2>&1
  REPLAY_FRONTMATTER=$(sed -n 1,5p "$REPO_ROOT/domains/sdlc-light/roles/lead.md")
  REPLAY_TARGET="$PROJECT/.cumaru/roles/lead.md"
}

# Wraps one fixture file in the canonical role frontmatter that doctor postchecks require.
replay_wrap() { printf '%s\n\n' "$REPLAY_FRONTMATTER"; cat "$1"; }

# Serves the fixture source as the canonical role and installs the fixture local body.
replay_fixture() {
  fixture="$REPO_ROOT/tests/fixtures/update-tags/$1"
  replay_wrap "$fixture/source.md" > "$CUMARU_TEST_SOURCE/domains/sdlc-light/roles/lead.md"
  replay_wrap "$fixture/local.md" > "$REPLAY_TARGET"
}

# Rewrites one top-level key of the served main config to model a version or domain gate.
source_config_set() {
  sed "s/^$1: .*/$1: $2/" "$CUMARU_TEST_SOURCE/domains/sdlc-light/config.yaml" > "$NATIVE_TMP/config.yaml"
  mv "$NATIVE_TMP/config.yaml" "$CUMARU_TEST_SOURCE/domains/sdlc-light/config.yaml"
}

# Materializes one adopter intake item from the installed template with explicit tracker provenance.
tracker_item() {
  mkdir -p "$(dirname "$PROJECT/.cumaru/$3")"
  sed -e "s/^key: .*/key: $2/" -e "s/^tracker: .*/tracker: $4/" -e 's/^targets: \[\]/targets: [meta]/' \
    "$PROJECT/.cumaru/templates/$1" > "$PROJECT/.cumaru/$3"
  printf '\n## Refined local context\n\nCurated %s acceptance stays adopter-owned.\n' "$4" >> "$PROJECT/.cumaru/$3"
}

# Commits every project change so the next apply starts from a clean recovery point.
git_commit_all() {
  (cd "$PROJECT" && git add -A && git -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm "$1")
}

# Applies a canonical intake index refresh twice and requires the second run to change nothing.
tracker_refresh_twice() {
  cli update intake/index.md --apply >/dev/null 2>&1 || return
  git_commit_all 'canonical intake index' || return
  first=$(snapshot)
  cli update intake/index.md --apply >/dev/null 2>&1 || return
  test "$(snapshot)" = "$first"
}

# Installs a fixture and runs doctor once so the dated drift cache exists before snapshots.
doctor_setup() {
  replay_setup
  cli doctor >/dev/null 2>&1
}

# Writes one specification leaf with the sdlc-light specs frontmatter contract.
spec_leaf() {
  mkdir -p "$(dirname "$1")"
  printf -- '---\nhuman_revised: false\nname: %s\nsummary: Area leaf behavior is available after explicit selection here.\ndepends-on: []\ntargets: [meta]\n---\n\n# Leaf\n' "$2" > "$1"
}

# Replaces the lead role summary with N repeated ASCII letters to probe length boundaries.
summary_repeat() {
  COUNT=$1 perl -pi -e 's/^summary: .*/"summary: " . ("a" x $ENV{COUNT})/e' "$PROJECT/.cumaru/roles/lead.md"
}

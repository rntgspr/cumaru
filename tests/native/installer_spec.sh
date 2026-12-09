Include tests/native/helpers.sh

# Prepares a scratch installer copy publishing into a redirected prefix, with a release cURL stub.
installer_setup() {
  native_setup
  RELEASE="$NATIVE_TMP/release"
  PREFIX="$NATIVE_TMP/prefix/bin"
  SENTINEL="$NATIVE_TMP/executed"
  mkdir -p "$RELEASE" "$PREFIX" "$HOME/.config"
  sed "s#^BIN_DIR=.*#BIN_DIR=\"$PREFIX\"#" "$REPO_ROOT/src/install.sh" > "$NATIVE_TMP/install.sh"
  case "$(uname -s)/$(uname -m)" in
    Darwin/arm64) ASSET=cumaru-aarch64-apple-darwin ;;
    Darwin/x86_64) ASSET=cumaru-x86_64-apple-darwin ;;
    Linux/aarch64|Linux/arm64) ASSET=cumaru-aarch64-unknown-linux-musl ;;
    *) ASSET=cumaru-x86_64-unknown-linux-musl ;;
  esac
  printf '#!/bin/sh\n: > "%s"\necho "cumaru 9.9.9"\n' "$SENTINEL" > "$RELEASE/$ASSET"
  printf '%s  %s\n' "$(checksum "$RELEASE/$ASSET")" "$ASSET" > "$RELEASE/SHA256SUMS"
  cat > "$NATIVE_TMP/bin/curl" <<'STUB'
#!/usr/bin/env bash
# Serves release assets from $RELEASE; -w prints the status after the body, like cURL.
out= write= url=
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out=$2; shift ;;
    -w) write=$2; shift ;;
    -*) ;;
    *) url=$1 ;;
  esac
  shift
done
file="$RELEASE/${url##*/}"
case "$url" in
  https://github.com/rntgspr/cumaru/releases/download/9.9.9/*) ;;
  *) echo "unexpected URL: $url" >&2; exit 1 ;;
esac
if [ ! -f "$file" ]; then
  [ -n "$write" ] && printf 404
  echo "curl: (22) The requested URL returned error: 404" >&2
  exit 22
fi
cp "$file" "$out"
[ -n "$write" ] && printf 200
exit 0
STUB
  chmod +x "$NATIVE_TMP/bin/curl"
  export RELEASE
  printf 'old-binary\n' > "$PREFIX/cumaru"
  printf '{"version":"0.0.1"}\n' > "$HOME/.config/cumaru.json"
}

# Prints one file's SHA-256 with whichever tool the host provides.
checksum() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi
}

# Runs the scratch installer for the stubbed release.
run_installer() { bash "$NATIVE_TMP/install.sh" 9.9.9; }

# Lists every entry left in the scratch prefix.
prefix_files() { ls -A "$PREFIX"; }

# Records the preexisting executable and config bytes.
installed_state() { cksum "$PREFIX/cumaru" "$HOME/.config/cumaru.json"; ls -A "$PREFIX"; }

Describe 'native scratch installer (issue 180)'
  BeforeEach 'installer_setup'
  AfterEach 'native_cleanup'

  It 'publishes one verified executable and config inside the scratch prefix'
    export PATH="$PREFIX:$PATH"
    When call run_installer
    The status should be success
    The output should include "Installed cumaru 9.9.9 to $PREFIX/cumaru"
    The error should equal ''
    The contents of file "$PREFIX/cumaru" should equal "$(cat "$RELEASE/$ASSET")"
    The contents of file "$HOME/.config/cumaru.json" should equal '{"version":"9.9.9"}'
    The result of function prefix_files should equal cumaru
  End

  It 'keeps the encoder selected by model pull'
    export PATH="$PREFIX:$PATH"
    printf '{"model":"venusaur","version":"0.0.1"}\n' > "$HOME/.config/cumaru.json"
    When call run_installer
    The status should be success
    The output should include "Installed cumaru 9.9.9 to $PREFIX/cumaru"
    The contents of file "$HOME/.config/cumaru.json" should equal '{"version":"9.9.9","model":"venusaur"}'
  End

  It 'warns when an earlier PATH entry shadows the new install'
    printf '#!/bin/sh\n' > "$NATIVE_TMP/bin/cumaru"
    chmod +x "$NATIVE_TMP/bin/cumaru"
    When call run_installer
    The status should be success
    The output should include "Installed cumaru 9.9.9 to $PREFIX/cumaru"
    The error should equal "Warning: $NATIVE_TMP/bin/cumaru precedes $PREFIX/cumaru in PATH; remove it or reorder PATH to use this install."
    The contents of file "$PREFIX/cumaru" should equal "$(cat "$RELEASE/$ASSET")"
  End

  It 'publishes nothing when the asset download fails'
    rm "$RELEASE/$ASSET"
    before=$(installed_state)
    When call run_installer
    The status should equal 1
    The error should include 'was not found (HTTP 404)'
    The path "$SENTINEL" should not be exist
    The value "$(installed_state)" should equal "$before"
  End

  Context 'rejected checksum data'
  Parameters
    'rm "$RELEASE/SHA256SUMS"' 'failed to download SHA256SUMS'
    ': > "$RELEASE/SHA256SUMS"' 'no single valid entry'
    'printf "nothex  %s\n" "$ASSET" > "$RELEASE/SHA256SUMS"' 'no single valid entry'
    'cat "$RELEASE/SHA256SUMS" "$RELEASE/SHA256SUMS" > "$RELEASE/dup" && mv "$RELEASE/dup" "$RELEASE/SHA256SUMS"' 'no single valid entry'
    'printf "%064d  %s\n" 0 "$ASSET" > "$RELEASE/SHA256SUMS"' 'checksum mismatch'
  End
  It "never runs the candidate: $2"
    eval "$1"
    before=$(installed_state)
    When call run_installer
    The status should equal 1
    The error should include "$2"
    The output should be blank
    The path "$SENTINEL" should not be exist
    The value "$(installed_state)" should equal "$before"
  End
  End
End

# Runs the whole README install block under bash with pipefail off, an older cumaru on PATH, and a private TMPDIR.
readme_block() {
  block=$(awk '/^\($/{on=1} on{print} /^\) && cumaru/{exit}' "$REPO_ROOT/README.md")
  OLD="$NATIVE_TMP/old"
  OLD_SENTINEL="$NATIVE_TMP/old-ran"
  mkdir -p "$OLD" "$NATIVE_TMP/tmp"
  printf '#!/bin/sh\n: > "%s"\necho "cumaru 0.0.1"\n' "$OLD_SENTINEL" > "$OLD/cumaru"
  printf '#!/bin/sh\necho "1111111111111111111111111111111111111111\trefs/tags/9.9.9"\n' > "$NATIVE_TMP/bin/git"
  chmod +x "$OLD/cumaru" "$NATIVE_TMP/bin/git"
  rm -f "$PREFIX/cumaru"
  PATH="$PREFIX:$OLD:$PATH" TMPDIR="$NATIVE_TMP/tmp" bash +o pipefail -c "$block"
}

# Lets the release cURL stub also serve the scratch installer from the documented raw URL.
serve_installer() {
  sed -i.bak 's#^case "$url" in#case "$url" in\n  https://raw.githubusercontent.com/rntgspr/cumaru/main/src/install.sh) cp "$INSTALLER" "$out"; exit 0 ;;#' "$NATIVE_TMP/bin/curl"
  rm "$NATIVE_TMP/bin/curl.bak"
  export INSTALLER="$NATIVE_TMP/install.sh"
}

Describe 'documented install block (issue 180)'
  BeforeEach 'installer_setup'
  AfterEach 'native_cleanup'

  It 'fails, skips the version checks, and cleans up when the download fails'
    printf '#!/bin/sh\necho "curl: (6) Could not resolve host" >&2\nexit 6\n' > "$NATIVE_TMP/bin/curl"
    When call readme_block
    The status should be failure
    The output should be blank
    The error should include 'Could not resolve host'
    The path "$NATIVE_TMP/old-ran" should not be exist
    The path "$SENTINEL" should not be exist
    The value "$(ls -A "$NATIVE_TMP/tmp")" should be blank
  End

  It 'fails without running the old binary when the installer fails'
    serve_installer
    rm "$RELEASE/SHA256SUMS"
    When call readme_block
    The status should be failure
    The output should be blank
    The error should include 'failed to download SHA256SUMS'
    The path "$NATIVE_TMP/old-ran" should not be exist
    The value "$(ls -A "$NATIVE_TMP/tmp")" should be blank
  End

  It 'installs, then runs the checks against the new binary'
    serve_installer
    When call readme_block
    The status should be success
    The output should include 'Installed cumaru 9.9.9'
    The output should include 'cumaru 9.9.9'
    The path "$NATIVE_TMP/old-ran" should not be exist
    The value "$(ls -A "$NATIVE_TMP/tmp")" should be blank
  End
End

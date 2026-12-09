Include tests/native/helpers.sh

# Rare inputs either produce valid TSV with the documented status or fail explicitly, and previews change no byte.

Describe 'native tree path and YAML edges'
  BeforeEach 'tree_setup'
  AfterEach 'native_cleanup'

  It 'keeps UTF-8 names and rejects control characters and symlinks without raw output'
    write_md "$PROJECT/.cumaru/ação.md" 'Unicode file names keep their exact UTF-8 bytes here.'
    write_md "$PROJECT/.cumaru/$(printf 'tab\tname').md" 'Tab separated names would corrupt the TSV row output.'
    write_md "$PROJECT/.cumaru/$(printf 'nl\nname').md" 'Newline names would corrupt the TSV row output too.'
    write_md "$NATIVE_TMP/outside.md" 'Outside file reached through a symlink must not leak out.'
    ln -s area "$PROJECT/.cumaru/link"
    ln -s "$NATIVE_TMP/outside.md" "$PROJECT/.cumaru/out.md"
    When call cli tree
    The status should equal 1
    The output should include 'ação.md	Unicode file names keep their exact UTF-8 bytes here.'
    The output should not include 'name.md'
    The output should not include 'Outside file'
    The lines of output should equal 4
    The error should include "\$'tab\\tname.md': candidate path contains a control character"
    The error should include "\$'nl\\nname.md': candidate path contains a control character"
    The error should include 'link: symlinks are not supported'
    The error should include 'out.md: symlinks are not supported'
  End

  It 'accepts quoted and strip-folded summaries and rejects clip-folded and non-string forms'
    printf -- '---\nhuman_revised: false\nsummary: "Double quoted summary with an escaped \\"quote\\" inside."\n---\n# F\n' > "$PROJECT/.cumaru/dq.md"
    printf -- '---\nhuman_revised: false\nsummary: >-\n  Folded strip summaries join lines into one\n  readable sentence.\n---\n# F\n' > "$PROJECT/.cumaru/strip.md"
    printf -- '---\nhuman_revised: false\nsummary: >\n  Folded clip summaries keep a trailing newline\n  that fails trimming.\n---\n# F\n' > "$PROJECT/.cumaru/clip.md"
    printf -- '---\nhuman_revised: false\nsummary: [not, a, string]\n---\n# F\n' > "$PROJECT/.cumaru/seq.md"
    When call cli tree
    The status should equal 1
    The output should include 'dq.md	Double quoted summary with an escaped "quote" inside.'
    The output should include 'strip.md	Folded strip summaries join lines into one readable sentence.'
    The output should not include 'clip.md'
    The output should not include 'seq.md'
    The error should include 'clip.md: summary must be trimmed'
    The error should include 'seq.md: summary must be a YAML string'
  End

  It 'reads CRLF frontmatter and headings without emitting carriage returns'
    printf -- "---\r\nhuman_revised: false\r\nsummary: 'CRLF frontmatter summary stays readable for tree rows.'\r\n---\r\n# Title\r\n\r\n## Pipe | and \`code\` heading\r\n" > "$PROJECT/.cumaru/crlf.md"
    crlf_rows() { cli tree && cli map crlf.md; }
    When call crlf_rows
    The status should equal 0
    The output should include 'crlf.md	CRLF frontmatter summary stays readable for tree rows.'
    The output should include 'crlf.md:5,7	# Title'
    The output should include 'crlf.md:7,7	## Pipe | and `code` heading'
    The output should not include "$(printf '\r')"
  End
End

Describe 'native coverage scope edges'
  BeforeEach 'installed_setup'
  AfterEach 'native_cleanup'

  It 'reports foreign targets and ignores rows hosted outside the spec pillar'
    mkdir -p "$PROJECT/src" "$PROJECT/vendor"
    printf 'kept\n' > "$PROJECT/src/kept.rs"
    printf 'filtered\n' > "$PROJECT/vendor/lib.rs"
    perl -pi -e 's/coverage: \{source: \[\]\}/coverage: {source: ["src\/*"]}/' "$PROJECT/.cumaru/config.yaml"
    write_md "$PROJECT/.cumaru/specs/refs.md" 'Reference fixture exercises foreign and filtered coverage.'
    cat >> "$PROJECT/.cumaru/specs/refs.md" <<'EOF'
<!-- cumaru:reference -->
| Link | Description |
|---|---|
| [kept](src/kept.rs) | In scope. |
| [lib](vendor/lib.rs) | Filtered by coverage.source. |
<!-- /cumaru:reference -->
EOF
    write_md "$PROJECT/.cumaru/plans/host.md" 'Plan host rows sit outside the specification pillar.'
    cat >> "$PROJECT/.cumaru/plans/host.md" <<'EOF'
<!-- cumaru:reference -->
| Link | Description |
|---|---|
| [kept](src/kept.rs) | Hosted outside specs. |
<!-- /cumaru:reference -->
EOF
    git_baseline
    before=$(snapshot)
    coverage_both() { cli coverage --rows && cli coverage; }
    When call coverage_both
    The status should equal 0
    The output should include "covered	src/kept.rs	specs/refs.md"
    The output should include "foreign	vendor/lib.rs	specs/refs.md"
    The output should not include 'plans/host.md'
    The output should include '[foreign]   1 referenced file(s) outside the source scope'
    The output should include '[note]      1 reference row(s) hosted outside specs/ ignored'
    The error should be blank
    The value "$(snapshot)" should equal "$before"
  End
End

Describe 'native update preview for every adapter'
  BeforeEach 'native_setup'
  AfterEach 'native_cleanup'

  Parameters
    claude
    codex
    opencode
  End

  It "changes no byte when previewing the $1 integration and an optional skill"
    cli install agent "$1" --domain sdlc-light >/dev/null 2>&1
    git_baseline
    before=$(snapshot)
    previews() { cli update && cli update agent "$1" && cli update skills "$1" --with git; }
    When call previews "$1"
    The status should equal 0
    The output should not be blank
    The value "$(snapshot)" should equal "$before"
  End
End

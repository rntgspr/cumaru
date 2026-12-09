Include tests/native/helpers.sh

# Installs vault-memory and warms doctor's daily reference cache.
graph_setup() {
  native_setup
  cli install agent codex --domain vault-memory >/dev/null 2>&1 || return
  cli doctor >/dev/null 2>&1
  return 0
}

# Writes the directory node memories/<name>/index.md from the shipped template with `key: value` frontmatter overrides.
memory() {
  name=$1
  shift
  mkdir -p "$PROJECT/.cumaru/memories/$name"
  file="$PROJECT/.cumaru/memories/$name/index.md"
  cp "$PROJECT/.cumaru/templates/memory.md" "$file"
  for pair in "$@"; do
    perl -pi -e "s/^${pair%%:*}:.*/$pair/" "$file"
  done
  perl -pi -e 's/^# .*/# Node/' "$file"
  grep -q '^# ' "$file" || printf '\n# Node\n' >> "$file"
}

Describe 'native doctor graph integrity (issue 177)'
  AfterEach 'native_cleanup'

  It 'keeps an intact graph clean without writing'
    graph_setup
    memory a 'aliases: [Acme]' 'contradicts: [b]'
    memory b 'aliases: [Acme Corp]' 'contradicts: [a]'
    before=$(snapshot)
    When call cli doctor
    The status should be success
    The output should include '[ok] Graph integrity'
    The output should include '[ok] Graph review'
    The value "$(snapshot)" should equal "$before"
  End

  It 'fails on an alias claimed by two nodes and names both paths'
    graph_setup
    memory a 'aliases: [Acme]'
    memory b 'aliases: [acme]'
    When call cli doctor
    The status should equal 1
    The output should include "aliases value 'acme' is claimed by memories/a/index.md, memories/b/index.md"
  End

  It 'fails on a superseded node without superseded-by'
    graph_setup
    memory a 'status: superseded'
    When call cli doctor
    The status should equal 1
    The output should include "memories/a/index.md: status is 'superseded' but 'superseded-by' is empty"
  End

  It 'warns on a one-sided contradicts edge and an open disputed node'
    graph_setup
    memory a 'status: disputed' 'contradicts: [b]'
    memory b
    before=$(snapshot)
    When call cli doctor
    The status should be success
    The output should include "memories/a/index.md: contradicts -> memories/b/index.md has no reciprocal 'contradicts' edge"
    The output should include "memories/a/index.md: status is 'disputed'; resolve it"
    The value "$(snapshot)" should equal "$before"
  End

  It 'reports no graph checks for a domain without graph rules'
    native_setup
    cli install agent codex --domain sdlc-light >/dev/null 2>&1
    cli doctor >/dev/null 2>&1
    When call cli doctor
    The status should be success
    The output should not include 'Graph'
  End
End

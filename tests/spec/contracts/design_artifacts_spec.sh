Include tests/spec/contracts/spec_helper.sh

Describe 'design domain authoring contracts'
  BeforeEach 'contract_tmp_setup'
  AfterEach 'contract_tmp_cleanup'

  # Resolve literal skill and template dependencies from the shipped recipes.
  check_design_references() {
    local domain="$CONTRACT_ROOT/domains/design-as-code" reference
    local references skill sources=("$domain/templates" "$domain/roles"
      "$domain/intake" "$domain/research" "$domain/assets" "$domain/plans"
      "$domain/specs" "$domain/concepts" "$domain/domain.md" "$domain/bootstrap.md")
    for skill in "$domain"/skills/*/SKILL.md; do
      reference=${skill#"$domain"/}
      # Universal recipes discuss other domains; validate domain-owned recipes here.
      if [[ "$reference" != skills/cumaru-install/SKILL.md &&
        -f "$CONTRACT_ROOT/domains/__base/$reference" ]]; then
        continue
      fi
      sources+=("$skill")
    done

    references=$(grep -rhoE 'templates/[a-z-]+\.md|cumaru-[a-z-]+' \
      "${sources[@]}" | sort -u)

    while IFS= read -r reference; do
      case "$reference" in
        cumaru-*)
          if [[ -f "$domain/disciplines/$reference.md" ]]; then
            reference="disciplines/$reference.md"
          else
            reference="skills/$reference/SKILL.md"
          fi
          ;;
      esac
      test -f "$domain/$reference" || {
        printf 'missing design dependency: %s\n' "$reference"
        return 1
      }
    done <<< "$references"
  }

  # Compare entity template keys to the actual domain configuration contract.
  check_design_template_metadata() {
    local domain="${1:-$CONTRACT_ROOT/domains/design-as-code}" template node keys actual required key
    while IFS='|' read -r template node; do
      keys=$(yq -r "$node.frontmatter | to_entries[] | select(.value.optional != true) | .key + \"!\", ($node.frontmatter | to_entries[] | select(.value.optional == true) | .key)" "$domain/config.yaml") || return
      actual=$(yq --front-matter=extract -r 'keys | .[]' "$domain/templates/$template.md") || return
      required=$(printf '%s\n' "$keys" | sed -n 's/!$//p')

      while IFS= read -r key; do
        [[ -n "$key" ]] || continue
        printf '%s\n' "$actual" | grep -Fxq "$key" || {
          printf '%s: missing required key %s\n' "$template" "$key"
          return 1
        }
      done <<< "$required"

      while IFS= read -r key; do
        [[ -n "$key" ]] || continue
        case "$key" in human_revised|summary) continue ;; esac
        printf '%s\n' "$keys" | sed 's/!$//' | grep -Fxq "$key" || {
          printf '%s: undeclared key %s\n' "$template" "$key"
          return 1
        }
      done <<< "$actual"
    done <<'MAPPINGS'
intake-brief|.root.intake."*.md"
research|.root.research."*"
concept|.root.concepts."*"
plan|.root.plans."*"
task|.root.plans."*"."t*.md"
handoff|.root.plans."*"."handoff-t*.md"
delta-draft|.root.plans."*"."delta-draft.md"
spec|.root.specs."*"
spec|.root.specs."*"."*.md"
bootstrap|.root.specs."*"."*.md"
asset|.root.assets."*.md"
MAPPINGS
  }

  # Compare bootstrap working-note metadata to each configured concern destination.
  check_bootstrap_template_metadata() {
    local domain node keys actual required key
    while IFS='|' read -r domain node; do
      keys=$(yq -r "$node.frontmatter | to_entries[] | select(.value.optional != true) | .key + \"!\", ($node.frontmatter | to_entries[] | select(.value.optional == true) | .key)" \
        "$CONTRACT_ROOT/domains/$domain/config.yaml") || return
      actual=$(yq --front-matter=extract -r 'keys | .[]' \
        "$CONTRACT_ROOT/domains/$domain/templates/bootstrap.md") || return
      required=$(printf '%s\n' "$keys" | sed -n 's/!$//p')

      while IFS= read -r key; do
        [[ -n "$key" ]] || continue
        printf '%s\n' "$actual" | grep -Fxq "$key" || {
          printf '%s bootstrap: missing required key %s\n' "$domain" "$key"
          return 1
        }
      done <<< "$required"

      while IFS= read -r key; do
        [[ -n "$key" ]] || continue
        case "$key" in human_revised|summary) continue ;; esac
        printf '%s\n' "$keys" | sed 's/!$//' | grep -Fxq "$key" || {
          printf '%s bootstrap: undeclared key %s\n' "$domain" "$key"
          return 1
        }
      done <<< "$actual"
    done <<'MAPPINGS'
sdlc-full|.root.specs."*"."*.md"
sdlc-light|.root.specs."*"."*.md"
iac-basic|.root.topology."*"."*.md"
qa-basic|.root.coverage."*"."*.md"
MAPPINGS
  }

  # Prove a valid summary cannot mask missing metadata outside the design domain.
  reject_sdlc_bootstrap_without_required_metadata() {
    local fixture="$CONTRACT_TMP/domains"

    mkdir -p "$fixture"
    cp -R "$CONTRACT_ROOT/domains/sdlc-full" "$fixture/sdlc-full"
    yq -i --front-matter=process 'del(.targets)' \
      "$fixture/sdlc-full/templates/bootstrap.md" || return

    local CONTRACT_ROOT="$CONTRACT_TMP"
    check_bootstrap_template_metadata
  }
  # Prove a valid summary cannot mask missing required bootstrap metadata.
  reject_bootstrap_without_required_metadata() {
    local domain="$CONTRACT_TMP/design-as-code"

    cp -R "$CONTRACT_ROOT/domains/design-as-code" "$domain"
    yq -i --front-matter=process 'del(.name)' "$domain/templates/bootstrap.md" || return
    check_design_template_metadata "$domain"
  }

  # Ensure handoff references separate repository files from knowledge artifacts.
  check_design_handoff_reference_boundaries() {
    local template="$CONTRACT_ROOT/domains/design-as-code/templates/handoff.md"

    grep -Fq 'relative to the project root' "$template" &&
      grep -Fq 'do not use `.cumaru/` paths or paths containing' "$template" &&
      grep -Fq 'Leave the table empty when the task changed only Cumaru knowledge' "$template" &&
      grep -Fq 'outside `touched`' "$template"
  }

  # Keep active-plan context complete but bounded across domain and role guidance.
  check_design_plan_context_contract() {
    local domain="$CONTRACT_ROOT/domains/design-as-code"

    grep -Fq 'The canonical acceptance source' "$domain/domain.md" &&
      grep -Fq 'explicitly linked or listed by the plan, task, or review dispatch' "$domain/domain.md" &&
      grep -Fq 'Asset-only maintenance may use `scope: []` and task `concerns: []`' "$domain/domain.md" &&
      grep -Fq 'Do not load sibling briefs, concepts, research, assets, plans, or' "$domain/domain.md" &&
      ! grep -Fq 'traversal starts from those nodes, nothing else' "$domain/domain.md" &&
      grep -Fq "domain.md\`'s **Plan-scoped entry**" "$domain/roles/lead.md" &&
      grep -Fq "domain.md\`'s **Plan-scoped entry**" "$domain/roles/designer.md" &&
      grep -Fq "domain.md\`'s **Plan-scoped entry**" "$domain/roles/reviewer.md" &&
      grep -Fq '[Brief](../../intake/<KEY>.md)' "$domain/templates/plan.md" &&
      grep -Fq '[Selected concept](../../concepts/<slug>/index.md)' "$domain/templates/plan.md" &&
      grep -Fq '[Research](../../research/<slug>/index.md)' "$domain/templates/plan.md" &&
      grep -Fq 'remove the maintenance-only Overview' "$domain/templates/plan.md" &&
      grep -Fq 'use `scope: []` and task `concerns: []`' "$domain/templates/plan.md" &&
      grep -Fq 'affected asset records' "$domain/templates/task.md" &&
      grep -Fq 'do not restate them as a competing acceptance contract' "$domain/templates/task.md" &&
      grep -Fq 'not switch an active role or expand its permissions' "$domain/domain.md" &&
      grep -Fq 'Execute only the task and allowed files dispatched by Design Lead' "$domain/roles/designer.md" &&
      grep -Fq 'do not implement fixes' "$domain/roles/reviewer.md"
  }

  # Keep tracker choice on adopter-owned briefs instead of canonical index metadata.
  check_design_tracker_ownership() {
    local domain="$CONTRACT_ROOT/domains/design-as-code"

    [ "$(yq --front-matter=extract -r '.tracker // "absent"' "$domain/intake/index.md")" = absent ] &&
      [ "$(yq -r '.root.intake.frontmatter // "absent"' "$domain/config.yaml")" = absent ] &&
      grep -Fq 'There is no project-wide tracker registry on this index' "$domain/intake/index.md" &&
      grep -Fq 'actual tracker in scalar `tracker:`' "$domain/skills/cumaru-intake/SKILL.md" &&
      grep -Fq 'tracker registry on `intake/index.md`' "$domain/bootstrap.md" &&
      grep -Fq 'retire the tracker registry' "$domain/migration.md"
  }

  # Confirm the adopter-derived practices stay in the shipped templates.
  check_design_practices() {
    local domain="$CONTRACT_ROOT/domains/design-as-code"
    grep -Fq '## Reverse traceability (optional)' "$domain/templates/plan.md" &&
      grep -Fq 'a sample is not confirmed coverage' "$domain/templates/plan.md" &&
      grep -Fq 'it keeps status `considering`' "$domain/templates/concept.md" &&
      grep -Fq 'dated direction' "$domain/skills/cumaru-concept/SKILL.md" &&
      grep -Fq 'Name the verification level in Method' "$domain/templates/handoff.md" &&
      grep -Fq 'a lower level never stands in for a higher one' "$domain/templates/handoff.md"
  }

  It 'ships reverse traceability, direction approval, and the verification ladder'
    When call check_design_practices
    The status should be success
  End

  It 'ships every concrete skill and template dependency'
    When call check_design_references
    The status should be success
    The output should equal ''
    The stderr should equal ''
  End

  It 'aligns entity template metadata with config'
    When call check_design_template_metadata
    The status should be success
    The output should equal ''
    The stderr should equal ''
  End

  It 'rejects bootstrap metadata drift even when its summary remains valid'
    When call reject_bootstrap_without_required_metadata
    The status should be failure
    The output should include 'bootstrap: missing required key name'
    The stderr should equal ''
  End

  It 'aligns every remaining bootstrap template with its concern destination'
    When call check_bootstrap_template_metadata
    The status should be success
    The output should equal ''
    The stderr should equal ''
  End

  It 'rejects missing bootstrap targets even when summary remains valid'
    When call reject_sdlc_bootstrap_without_required_metadata
    The status should be failure
    The output should include 'sdlc-full bootstrap: missing required key targets'
    The stderr should equal ''
  End

  It 'separates project-file references from delivered knowledge artifacts'
    When call check_design_handoff_reference_boundaries
    The status should be success
    The output should equal ''
    The stderr should equal ''
  End

  It 'loads only declared plan acceptance, evidence, assets, and spec context'
    When call check_design_plan_context_contract
    The status should be success
    The output should equal ''
    The stderr should equal ''
  End

  It 'stores tracker provenance on briefs rather than the framework index'
    When call check_design_tracker_ownership
    The status should be success
    The output should equal ''
    The stderr should equal ''
  End
End

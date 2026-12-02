# frozen_string_literal: true

require "csv"
require "fileutils"
require "minitest/autorun"
require "pathname"
require "tmpdir"
require_relative "commercial_program_audit"

class CommercialProgramAuditTest < Minitest::Test
  ROOT = Pathname(__dir__).join("../../..").expand_path
  Model = AfterFour::CommercialValidation

  def test_canonical_program_has_exact_fail_closed_inventory
    result = Model::CommercialProgramAudit.new(root: ROOT).call

    assert_equal 28, result.metrics.fetch(:products)
    assert_equal 52, result.metrics.fetch(:combinations)
    assert_equal 48, result.metrics.fetch(:make_combinations)
    assert_equal 4, result.metrics.fetch(:buy_combinations)
    assert_equal 0, result.metrics.fetch(:verified_costs)
    assert_equal 0, result.metrics.fetch(:calculable_costs)
    assert_equal 77, result.metrics.fetch(:evidence_inventory_items)
    assert_equal 0, result.metrics.fetch(:evidence_intake_items)
    assert_equal 29, result.metrics.fetch(:external_dependency_items)
    assert_equal 29, result.metrics.fetch(:canonical_dependency_model_items)
    assert_equal 52, result.metrics.fetch(:trial_checklist_items)
    assert_equal 104, result.metrics.fetch(:packaging_requirements)
    assert_equal 104, result.metrics.fetch(:specified_packaging_rows)
    assert_equal 0, result.metrics.fetch(:physically_validated_packaging_rows)
    assert_equal 16, result.metrics.fetch(:packaging_component_profiles)
    assert_equal 4, result.metrics.fetch(:buy_internal_specifications)
    assert_equal 52, result.metrics.fetch(:delegated_decisions)
    assert_equal 48, result.metrics.fetch(:make_candidate_recipes)
    assert_equal 24, result.metrics.fetch(:make_candidate_products)
    assert_equal 24, result.metrics.fetch(:make_yield_scenarios)
    assert_equal 10, result.metrics.fetch(:unit_conversion_rules)
    assert_equal 43, result.metrics.fetch(:ingredient_requirements)
    assert_equal 37, result.metrics.fetch(:ingredient_public_market_references)
    assert_equal 6, result.metrics.fetch(:ingredient_public_scenarios)
    assert_equal 48, result.metrics.fetch(:make_validation_plans)
    assert_equal 8, result.metrics.fetch(:shared_component_candidates)
    assert_equal 0, result.metrics.fetch(:actual_make_runs)
    assert_equal 0, result.metrics.fetch(:accepted_make_runs)
    assert_equal 4, result.metrics.fetch(:management_reporting_policy_decisions)
    assert_equal 0, result.metrics.fetch(:actual_management_reporting_datasets)
    assert_equal 6, result.metrics.fetch(:operational_control_policy_decisions)
    assert_equal 0, result.metrics.fetch(:actual_controlled_operating_days)
    assert_equal 7, result.metrics.fetch(:professional_review_dossiers)
    assert_equal 0, result.metrics.fetch(:professional_conclusions_received)
    assert_equal 48, result.metrics.fetch(:make_shared_component_rows)
    assert_equal 20, result.metrics.fetch(:independent_review_index_items)
    assert_equal 21, result.metrics.fetch(:campaign_tasks)
    assert_equal 5, result.metrics.fetch(:owner_decision_preparations)
    assert_equal 5, result.metrics.fetch(:owner_decision_approvals)
    assert_equal 5, result.metrics.fetch(:owner_decision_dossiers)
    assert_equal 5, result.metrics.fetch(:owner_decision_dossier_approvals)
    assert_equal 11, result.metrics.fetch(:owner_decision_dependencies)
    assert_equal 2, result.metrics.fetch(:out_of_current_scope_dependencies)
    assert_equal 7, result.metrics.fetch(:professional_review_dependencies)
    assert_equal 27, result.metrics.fetch(:current_scope_dependency_items)
    assert_equal 1, result.metrics.fetch(:management_reporting_data_dependencies)
    assert_equal 6, result.metrics.fetch(:operational_activation_dependencies)
    assert_equal 32, result.metrics.fetch(:atomic_gaps)
    assert_equal 75, result.metrics.fetch(:ce03_ballots)
    assert_equal 4, result.metrics.fetch(:historical_owner_deferred_buy_records)
    assert result.metrics.frozen?
    assert result.artifact_digests.frozen?
  end

  def test_rejects_cross_artifact_sourcing_mismatch
    with_program_copy do |root|
      mutate_csv(root, :readiness) do |table|
        table.first["buy_make"] = "BUY_FINISHED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "readiness sourcing mismatch"
    end
  end

  def test_rejects_false_costing_readiness_campaign_state
    with_program_copy do |root|
      mutate_csv(root, :readiness) do |table|
        table.first["campaign_state"] = "COMPLETED_VERIFIED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "campaign state must remain blocked by external evidence"
    end
  end

  def test_rejects_unsupported_result_while_evidence_is_missing
    with_program_copy do |root|
      mutate_csv(root, :costing) do |table|
        table.first["unit_cost_result_vnd"] = "12345"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "unit_cost_result_vnd must remain blank"
    end
  end

  def test_rejects_provisional_recipe_quantity_as_a_fact
    with_program_copy do |root|
      mutate_csv(root, :make) do |table|
        table.first["actual_quantity_consumed_per_batch"] = "10"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "actual_quantity_consumed_per_batch must remain blank without accepted evidence"
    end
  end

  def test_rejects_public_buy_candidate_as_an_accepted_quotation
    with_program_copy do |root|
      mutate_csv(root, :buy) do |table|
        table.first["accepted_quotation_reference"] = "PUBLIC-LISTING"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "accepted_quotation_reference must remain blank without accepted evidence"
    end
  end

  def test_rejects_duplicate_evidence_identity
    with_program_copy do |root|
      mutate_csv(root, :evidence_inventory) do |table|
        table[1]["evidence_id"] = table[0]["evidence_id"]
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "duplicate evidence ID"
    end
  end

  def test_rejects_incomplete_external_dependency_evidence_requirement
    with_program_copy do |root|
      mutate_csv(root, :dependency_closure) do |table|
        table.first["required_evidence"] = nil
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "dependency closure row 1: required_evidence is required"
    end
  end

  def test_rejects_external_dependency_row_with_extra_field
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:dependency_closure))
      lines = path.readlines
      lines[1] = lines.fetch(1).sub(/\n\z/, ",unexpected\n")
      path.write(lines.join)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "dependency_closure row 1: exact CSV field count mismatch"
    end
  end

  def test_rejects_external_dependency_authorization_claim
    with_program_copy do |root|
      mutate_csv(root, :dependency_closure) do |table|
        table.first["current_authorization_status"] = "AUTHORIZED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "dependency closure row 1: unsupported authorization status"
    end
  end

  def test_rejects_external_dependency_decision_authority_drift
    with_program_copy do |root|
      mutate_csv(root, :dependency_closure) do |table|
        row = table.find { |candidate| candidate["dependency_id"] == "QPI-WS-C04-09" }
        row["decision_authority"] = "GENERIC_STAFF_ROLE"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "decision authority does not match the exact dependency boundary"
    end
  end

  def test_rejects_external_dependency_false_campaign_state
    with_program_copy do |root|
      mutate_csv(root, :dependency_closure) do |table|
        table.first["campaign_state"] = "COMPLETED_VERIFIED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "campaign state does not match the exact blocker"
    end
  end

  def test_rejects_reintroducing_core_accounting_tax_as_current_milestone_blockers
    with_program_copy do |root|
      mutate_csv(root, :dependency_closure) do |table|
        %w[QPI-CORE-OD-03 QPI-CORE-OD-04].each do |dependency_id|
          row = table.find { |candidate| candidate["dependency_id"] == dependency_id }
          row["campaign_state"] = "BLOCKED_PROFESSIONAL_REVIEW"
        end
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "campaign state does not match the exact blocker"
    end
  end

  def test_rejects_missing_current_scope_rebaseline_marker
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:executive_report))
      path.write(path.read.sub("COMMERCIAL_SCOPE_REBASELINE_2026_12_02", "REMOVED_MARKER"))

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "current Commercial scope re-baseline marker missing"
    end
  end

  def test_rejects_stale_workbook_owner_and_professional_statuses
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:milestone_workbook))
      text = path.read
        .sub("Seven current-purpose packages remain `BLOCKED_PROFESSIONAL_REVIEW`; " \
             "the two `CORE-OD-03/04` packages are dormant `OUT_OF_CURRENT_SCOPE`",
             "All nine packages remain `BLOCKED_PROFESSIONAL_REVIEW`")
        .sub("| B. Owner-gated decisions — not authorization-ready |",
             "| B. Owner decisions genuinely ready now |")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "Milestone workbook professional-review status is stale"
      assert_includes error.message, "Milestone workbook Owner-gated rows are falsely presented as ready"
    end
  end

  def test_rejects_missing_post_merge_development_baseline
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:project_status_register))
      path.write(path.read.sub(
        "synchronized `development` at `#{Model::CommercialProgramAudit::PR_178_MERGE_SHA}` after PR #178",
        "synchronized `development` at an unverified revision"
      ))

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "current development baseline declaration missing"
    end
  end

  def test_rejects_obsolete_pending_integration_declaration
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:execution_manifest))
      path.write(path.read + <<~MARKDOWN)

        **Current stacked I branch:** `commercial/workstream-03-cross-workstream-reconciliation` (depends on integration of all preceding delegated-campaign branches before a development-targeted PR is opened)
      MARKDOWN

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "obsolete pending-integration declaration remains"
    end
  end

  def test_rejects_false_a_to_i_internal_completion_status
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:execution_manifest))
      path.write(path.read.gsub(
        "DELEGATED_CAMPAIGN_A_I_INTERNAL_WORK_COMPLETE__EXTERNAL_DEPENDENCIES_REMAIN",
        "DELEGATED_CAMPAIGN_COMPLETE__MILESTONE_A_COMPLETE"
      ))

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact internal-completion/external-dependency status mismatch"
    end
  end

  def test_rejects_reintroduced_tax_accounting_costing_requirement
    with_program_copy do |root|
      mutate_csv(root, :readiness) do |table|
        table.first["missing_required_inputs"] += "|TAX_ACCOUNTING_INPUT"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "missing-input inventory mismatch"
    end
  end

  def test_rejects_owner_decision_dependency_without_consolidated_packet
    with_program_copy do |root|
      mutate_csv(root, :dependency_closure) do |table|
        owner_row = table.find { |row| row["dependency_id"] == "BUY-CRO" }
        owner_row["authoritative_package_reference"] = "Canonical BUY CSV only"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "five Commercial Owner-decision rows must reference the consolidated packet"
    end
  end

  def test_rejects_missing_operational_activation_dependency
    with_program_copy do |root|
      mutate_csv(root, :dependency_closure) do |table|
        row = table.find { |candidate| candidate["dependency_id"] == "OPS-CASH-ACTIVATION" }
        row["dependency_id"] = "REMOVED-OPS-CASH-ACTIVATION"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact dependency identity and order mismatch"
    end
  end

  def test_rejects_weakened_operational_activation_contract
    with_program_copy do |root|
      mutate_csv(root, :dependency_closure) do |table|
        row = table.find { |candidate| candidate["dependency_id"] == "OPS-CASH-ACTIVATION" }
        row["acceptance_criteria"] = "Any nonzero variance may be released without hold"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "reviewed full-row content digest mismatch"
    end
  end

  def test_rejects_stale_ce03_or_work_package_reconciliation
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:dependency_closure_plan))
      text = path.read
        .sub("four BUY `-01` controls record `OWNER_DEFERRED_2026-12-02`",
             "four BUY `-01` controls record `PENDING_OWNER_DECISION`")
        .sub("| E — Practical validation program |", "| E — Qualified conclusions |")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact CE-03 deferred/pending state missing"
      assert_includes error.message, "current Work Package deliverable map is incomplete"
    end
  end

  def test_rejects_false_owner_decision_packet_approval
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read.sub(
        "FIVE_OWNER_APPROVALS_RECORDED — NO_EXECUTION_AUTHORITY",
        "FIVE_OWNER_APPROVALS_RECORDED — EXECUTION_AUTHORIZED"
      )
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact non-authorizing decision state missing"
    end
  end

  def test_rejects_owner_decision_register_approval_date_or_status_drift
    with_program_copy do |root|
      mutate_csv(root, :owner_decision_register) do |table|
        table.first["decision_status"] = "BLOCKED_OWNER_DECISION"
        table.first["approval_date"] = nil
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact Owner-approved decision status mismatch"
      assert_includes error.message, "approval date must be 2026-12-02"
    end
  end

  def test_rejects_owner_decision_register_product_identity_drift
    with_program_copy do |root|
      mutate_csv(root, :owner_decision_register) do |table|
        table.find { |row| row["decision_id"] == "BUY-CHE" }["canonical_product"] = "Cheese"
        table.find { |row| row["decision_id"] == "BUY-BRO" }["canonical_product"] = "Bread"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "Owner decision register row 2: canonical Product mapping mismatch"
      assert_includes error.message, "Owner decision register row 3: canonical Product mapping mismatch"
    end
  end

  def test_rejects_owner_decision_register_physical_trial_authority_gap
    with_program_copy do |root|
      mutate_csv(root, :owner_decision_register) do |table|
        table.first["authorization_boundaries"] =
          table.first["authorization_boundaries"].sub("|NO_PHYSICAL_TRIAL_AUTHORITY", "")
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "non-procurement and non-execution boundaries are required"
    end
  end

  def test_rejects_owner_decision_register_approval_wording_drift
    with_program_copy do |root|
      mutate_csv(root, :owner_decision_register) do |table|
        table.first["exact_approval_wording"] = "Different approval wording."
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact approval wording must match its dossier"
    end
  end

  def test_rejects_missing_owner_decision_dossier
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_dossiers))
      text = path.read.sub(/^## 4\. `BUY-MUF`.*?(?=^## 5\. `PKG-ACQUISITION`)/m, "")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact unique ordered decision headings mismatch"
      assert_includes error.message, "BUY-MUF must have exactly one dossier"
    end
  end

  def test_rejects_missing_owner_decision_section
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read.sub(/^## 4\. `BUY-CRO`.*?(?=^## 5\. `BUY-CHE`)/m, "")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact unique ordered Owner-decision headings mismatch"
    end
  end

  def test_rejects_duplicate_owner_decision_section
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read
      section = text[/^## 4\. `BUY-CRO`.*?(?=^## 5\. `BUY-CHE`)/m]
      path.write(text.sub(/^## 5\. `BUY-CHE`/, "#{section}## 5. `BUY-CHE`"))

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact unique ordered Owner-decision headings mismatch"
    end
  end

  def test_rejects_reordered_owner_decision_sections
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read
      first = text[/^## 4\. `BUY-CRO`.*?(?=^## 5\. `BUY-CHE`)/m]
      second = text[/^## 5\. `BUY-CHE`.*?(?=^## 6\. `BUY-BRO`)/m]
      path.write(text.sub("#{first}#{second}", "#{second}#{first}"))

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact unique ordered Owner-decision headings mismatch"
    end
  end

  def test_rejects_truncated_owner_decision_record
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read.sub("10. **Exact response wording:**", "10. **Response omitted:**")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "BUY-CRO exact ordered nonblank ten-field record mismatch"
    end
  end

  def test_rejects_blank_owner_decision_record_value
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read.sub(/^1\. \*\*Question:\*\*.*$/, "1. **Question:**")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "BUY-CRO exact ordered nonblank ten-field record mismatch"
    end
  end

  def test_rejects_duplicate_owner_decision_record_label
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read.sub("1. **Question:**", "1. **Question:** Duplicate question\n1. **Question:**")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "BUY-CRO exact ordered nonblank ten-field record mismatch"
    end
  end

  def test_rejects_unknown_mandatory_value_approval_boundary
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read.sub(
        "If any mandatory specification value is `UNKNOWN`, select `DEFER_SPECIFICATION`",
        "Unknown mandatory values may be approved"
      )
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "unknown mandatory values must fail closed to deferral"
    end
  end

  def test_rejects_missing_core_od_04_response_form
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read.sub(/^### 11\.3 Future exact Owner response form.*?(?=^## 12\.)/m, "")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "CORE-OD-04 response form section missing or duplicated"
    end
  end

  def test_rejects_blank_buy_response_field
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read.sub(/^Specification version:.*$/, "Specification version:")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "BUY response form exact ordered nonblank field set mismatch"
    end
  end

  def test_rejects_blank_packaging_response_field
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read.sub(/^Candidate SKU:.*$/, "Candidate SKU:")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "packaging response form exact ordered nonblank field set mismatch"
    end
  end

  def test_rejects_missing_core_od_04_response_field
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      text = path.read.sub(/^Publication gate:.*\n/, "")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "CORE-OD-04 response form exact ordered nonblank field set mismatch"
    end
  end

  def test_rejects_core_od_04_token_relocated_outside_form
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:owner_decision_packet))
      token = "Readiness: READY_AFTER_ACCEPTED_QPI_01_AND_QPI_02"
      text = path.read.sub(token, "Readiness:").sub("## 12.", "#{token}\n\n## 12.")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "CORE-OD-04 response form exact ordered nonblank field set mismatch"
    end
  end

  def test_rejects_external_action_claim
    with_program_copy do |root|
      mutate_csv(root, :dependency_closure) do |table|
        table.first["external_action_status"] = "PERFORMED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "external action state does not match current scope"
    end
  end

  def test_rejects_claimed_trial_result_without_external_evidence
    with_program_copy do |root|
      mutate_csv(root, :trial_checklist) do |table|
        table.first["evidence_reference"] = "FABRICATED-TRIAL-EVIDENCE"
        table.first["result_status"] = "PASSED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "no trial evidence or result may be claimed"
    end
  end

  def test_rejects_packaging_scope_drift
    with_program_copy do |root|
      mutate_csv(root, :packaging_specification) do |table|
        table.first["variant"] = "UNAUTHORIZED_VARIANT"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact Product/Variant/channel mapping mismatch"
    end
  end

  def test_rejects_unsupported_packaging_compliance_claim
    with_program_copy do |root|
      mutate_csv(root, :packaging_specification) do |table|
        table.first["food_contact_declaration_evidence"] = "CERTIFIED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "food_contact_declaration_evidence must remain MISSING_INPUT"
    end
  end

  def test_rejects_packaging_row_without_a_known_component_profile
    with_program_copy do |root|
      mutate_csv(root, :packaging_specification) do |table|
        table.find { |row| row["packaging_requirement_id"] == "PKG-005-DINE_IN" }[
          "component_profile_id"
        ] = "PKG-PROFILE-UNKNOWN-DINE-IN"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "unknown component profile"
    end
  end

  def test_rejects_packaging_product_profile_drift
    with_program_copy do |root|
      mutate_csv(root, :packaging_specification) do |table|
        table.find { |row| row["packaging_requirement_id"] == "PKG-001-DINE_IN" }[
          "component_profile_id"
        ] = "PKG-PROFILE-FRIES-DINE-IN"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "Product is not applicable to component profile"
    end
  end

  def test_rejects_claimed_packaging_sample_result
    with_program_copy do |root|
      mutate_csv(root, :packaging_specification) do |table|
        table.find { |row| row["packaging_requirement_id"] == "PKG-004-TAKEAWAY" }[
          "sample_inspection_acceptance"
        ] = "PASSED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "no sample inspection or physical validation may be claimed"
    end
  end

  def test_rejects_full_packaging_specification_without_non_acquisition_boundary
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:full_packaging_specification))
      path.write(path.read.sub("NO_ACQUISITION_AUTHORITY", "REMOVED_BOUNDARY"))

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "full packaging specification: non-execution boundary missing"
    end
  end

  def test_rejects_delegated_buy_specification_as_external_acceptance
    with_program_copy do |root|
      mutate_csv(root, :buy_specification) do |table|
        table.first["downstream_status"] = "SUPPLIER_AND_COST_VERIFIED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "downstream evidence boundary mismatch"
    end
  end

  def test_rejects_muffin_direction_drift
    with_program_copy do |root|
      mutate_csv(root, :buy_specification) do |table|
        table.find { |row| row["product"] == "Muffin" }["flavor_formulation_direction"] =
          "Interchangeable flavors"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "delegated Product direction drift"
    end
  end

  def test_rejects_croissant_direction_drift
    with_program_copy do |root|
      mutate_csv(root, :buy_specification) do |table|
        table.find { |row| row["product"] == "Bánh croissant" }["flavor_formulation_direction"] =
          "Filled croissant"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "delegated Product direction drift"
    end
  end

  def test_rejects_contradictory_buy_direction_suffix
    with_program_copy do |root|
      mutate_csv(root, :buy_specification) do |table|
        row = table.find { |candidate| candidate["product"] == "Bánh croissant" }
        row["flavor_formulation_direction"] = "#{row['flavor_formulation_direction']}; with filling"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "delegated Product direction drift"
    end
  end

  def test_rejects_candidate_recipe_promoted_to_approved
    with_program_copy do |root|
      mutate_csv(root, :make_candidates) do |table|
        table.first["recipe_approval_status"] = "APPROVED"
        table.first["formula_classification"] = "APPROVED_RECIPE"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "candidate formula must remain provisional"
      assert_includes error.message, "Recipe candidate must remain unapproved"
    end
  end

  def test_rejects_delegated_validation_decision_content_drift
    with_program_copy do |root|
      mutate_csv(root, :delegated_decisions) do |table|
        decision = table.find { |row| row["decision_id"] == "AF-COM-DEC-VAL-01" }
        decision["scope"] = "One selected MAKE row only"
        decision["decision_statement"] = "One successful run automatically approves every Recipe"
        decision["assumptions_and_unresolved_limitations"] = "NONE"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "delegated decision register: reviewed full-row content digest mismatch"
    end
  end

  def test_rejects_management_reporting_policy_runtime_or_actual_data_claim
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:management_reporting_policy))
      text = path.read
        .sub("INTERNAL_ANALYTICAL_MODEL_COMPLETE__APPLICATION_RUNTIME_NOT_AUTHORIZED_OR_CHANGED",
             "PRODUCTION_RUNTIME_COMPLETE")
        .sub("**Actual AFTER FOUR period datasets supplied:** 0",
             "**Actual AFTER FOUR period datasets supplied:** 1")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact implementation boundary missing"
      assert_includes error.message, "zero-actual-dataset statement missing"
    end
  end

  def test_rejects_operational_control_policy_runtime_or_actual_operation_claim
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:operational_control_policy))
      text = path.read
        .sub("INTERNAL_CONTROL_FOUNDATION_COMPLETE__APPLICATION_RUNTIME_NOT_AUTHORIZED_OR_CHANGED",
             "PRODUCTION_RUNTIME_COMPLETE")
        .sub("**Actual controlled Operating Days assessed:** 0",
             "**Actual controlled Operating Days assessed:** 1")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact implementation boundary missing"
      assert_includes error.message, "zero-actual-operation statement missing"
    end
  end

  def test_rejects_professional_dossier_as_completed_review_or_engagement
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:professional_review_dossiers))
      text = path.read
        .sub("REVIEW_DOSSIERS_READY__NO_REVIEW_COMMISSIONED_OR_PERFORMED",
             "PROFESSIONAL_REVIEW_COMPLETE")
        .sub("**Professional conclusions received:** 0 of 7",
             "**Professional conclusions received:** 7 of 7")
        .sub("**Owner engagement decisions recorded:** 0 of 7",
             "**Owner engagement decisions recorded:** 7 of 7")
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact non-performance status missing"
      assert_includes error.message, "zero-conclusion/engagement boundary missing"
    end
  end

  def test_rejects_candidate_formula_or_direction_content_drift
    with_program_copy do |root|
      mutate_csv(root, :make_candidates) do |table|
        table.first["product_direction"] = "Fabricated different Product direction"
        table.first["candidate_formula_and_units"] = "Fabricated nonblank formula"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "reviewed claim content digest mismatch"
      assert_includes error.message, "Product direction does not match delegated decision"
    end
  end

  def test_rejects_reused_formula_across_independent_size_variants
    with_program_copy do |root|
      mutate_csv(root, :make_candidates) do |table|
        small = table.find { |row| row["product"] == "Trà đào cam sả" && row["variant"] == "S" }
        large = table.find { |row| row["product"] == "Trà đào cam sả" && row["variant"] == "L" }
        large["candidate_formula_and_units"] = small["candidate_formula_and_units"]
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "S/M/L formulas must be independently specified"
      assert_includes error.message, "reviewed claim content digest mismatch"
    end
  end

  def test_rejects_candidate_assurance_field_drift
    with_program_copy do |root|
      mutate_csv(root, :make_candidates) do |table|
        table.first["purchase_to_use_conversion_requirements"] = "NO EVIDENCE REQUIRED"
        table.first["expected_yield"] = "APPROVED OBSERVED YIELD"
        table.first["waste_assumption"] = "ZERO VERIFIED WASTE"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "reviewed full-row content digest mismatch"
    end
  end

  def test_rejects_claimed_make_physical_validation
    with_program_copy do |root|
      mutate_csv(root, :make_candidates) do |table|
        table.first["physical_validation_status"] = "PASSED"
        table.first["external_action_status"] = "PERFORMED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "physical-validation boundary mismatch"
      assert_includes error.message, "external action must remain unperformed and unauthorized"
    end
  end

  def test_rejects_make_yield_scenario_band_drift
    with_program_copy do |root|
      mutate_csv(root, :make_yield_scenarios) do |table|
        table.first["base_loss_percent"] = "6"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "MAKE yield scenarios: reviewed content digest mismatch"
    end
  end

  def test_rejects_linear_scaling_of_make_variants
    with_program_copy do |root|
      mutate_csv(root, :make_candidates) do |table|
        row = table.find { |candidate| candidate["variant"] == "M" }
        row["scaling_basis"] = "LINEAR_SCALE_FROM_SMALL"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "S/M/L must remain independently trialed"
    end
  end

  def test_rejects_make_validation_priority_or_wave_drift
    with_program_copy do |root|
      mutate_csv(root, :make_validation_plans) do |table|
        table.first["priority_rank"] = "48"
        table.first["priority_wave"] = "WAVE_4_LARGE_SIZE_COMPLETION"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "reviewed full-row content digest mismatch"
      assert_includes error.message, "priority ranks must be unique and complete"
      assert_includes error.message, "exact wave counts mismatch"
    end
  end

  def test_rejects_claimed_make_validation_execution_or_acceptance
    with_program_copy do |root|
      mutate_csv(root, :make_validation_plans) do |table|
        table.first["campaign_state"] = "COMPLETED"
        table.first["authorization_status"] = "AUTHORIZED"
        table.first["actual_run_count"] = "3"
        table.first["accepted_run_count"] = "3"
        table.first["external_action_status"] = "PERFORMED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "protocol state must remain ready but unauthorized"
      assert_includes error.message, "physical execution must require external authorization"
      assert_includes error.message, "no actual or accepted run may be claimed"
      assert_includes error.message, "external action must remain unperformed and unauthorized"
    end
  end

  def test_rejects_weakened_make_repeatability_contract
    with_program_copy do |root|
      mutate_csv(root, :make_validation_plans) do |table|
        table.first["minimum_conforming_runs"] = "1"
        table.first["repeatability_criteria"] = "One run automatically approves Recipe and statistics"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "minimum conforming-run contract mismatch"
      assert_includes error.message, "reviewed full-row content digest mismatch"
    end
  end

  def test_rejects_pooling_r04_and_r05_into_one_three_run_set
    with_program_copy do |root|
      mutate_csv(root, :make_validation_plans) do |table|
        row = table.find { |candidate| candidate["product"] == "Cà phê muối" }
        row["minimum_conforming_runs"] = "3"
        row["track_specific_run_requirement"] = "POOLED_R04_R05:3"
        row["sample_quantity_rule"] = "Three pooled salted-coffee portions"
        row["repeatability_criteria"] = "Average every track together"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "R04/R05 minimum must remain six non-pooled runs"
      assert_includes error.message, "exact R04/R05 3+3 separation contract mismatch"
      assert_includes error.message, "R04/R05 samples and repeatability must remain independently recorded"
      assert_includes error.message, "exact planned conforming-run total must remain 147"
    end
  end

  def test_rejects_incomplete_batch_sample_or_equipment_design
    with_program_copy do |root|
      mutate_csv(root, :make_validation_plans) do |table|
        row = table.find { |candidate| candidate["product"] == "Nước chanh" }
        row["sample_quantity_rule"] = "Three portions from one batch"
        row["equipment_requirements"] = "Use applicable tools"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact feasible batch sample/allocation design mismatch"
      assert_includes error.message, "measurement equipment capability contract is incomplete"
    end
  end

  def test_rejects_impractical_large_batch_allocation_or_coarse_small_volume_tool
    with_program_copy do |root|
      mutate_csv(root, :make_validation_plans) do |table|
        large_lemonade = table.find do |candidate|
          candidate["product"] == "Nước chanh" && candidate["variant"] == "L"
        end
        large_lemonade["sample_quantity_rule"] =
          large_lemonade["sample_quantity_rule"].sub("exactly 1", "exactly 3")
        small_peach_tea = table.find do |candidate|
          candidate["product"] == "Trà đào cam sả" && candidate["variant"] == "S"
        end
        small_peach_tea["equipment_requirements"] =
          small_peach_tea["equipment_requirements"].sub(
            "food-contact 1-50 ml measuring device <=1 ml", "graduated 10-50 ml vessel <=10 ml"
          )
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "exact feasible batch sample/allocation design mismatch"
      assert_includes error.message, "sub-10 ml Recipe input requires a <=1 ml volume device"
    end
  end

  def test_rejects_metric_only_tools_for_source_unit_recipe
    with_program_copy do |root|
      mutate_csv(root, :make_validation_plans) do |table|
        bac_xiu = table.find { |candidate| candidate["product"] == "Bạc xỉu" }
        bac_xiu["equipment_requirements"] = bac_xiu["equipment_requirements"]
          .gsub(/source-unit 0\.5-6 oz.*?conversion; /, "")
          .gsub(/source-unit tbsp\/tsp.*?conversion; /, "")
          .gsub(/source-unit cup.*?conversion; /, "")
        matcha = table.find { |candidate| candidate["product"] == "Matcha latte" }
        matcha["equipment_requirements"] = matcha["equipment_requirements"]
          .sub(/dual-display 32-212°F.*?observation; /, "")
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "source-unit Recipe input lacks matching measurement equipment"
      assert_includes error.message, "reviewed full-row content digest mismatch"
    end
  end

  def test_rejects_missing_validation_priority_factor
    with_program_copy do |root|
      mutate_csv(root, :make_validation_plans) do |table|
        table.first["priority_factor_assessment"] =
          table.first["priority_factor_assessment"].sub(/OPERATIONAL_RISK=[^;]+;/, "")
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "priority factor OPERATIONAL_RISK is missing"
      assert_includes error.message, "reviewed full-row content digest mismatch"
    end
  end

  def test_rejects_shared_component_candidate_promoted_to_operational_reuse
    with_program_copy do |root|
      mutate_csv(root, :make_component_candidates) do |table|
        table.first["reuse_scope"] = "OPERATIONAL_REUSE_APPROVED"
        table.first["approval_status"] = "APPROVED"
        table.first["approved_component_id"] = "SHARED-001"
        table.first["external_action_status"] = "PERFORMED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "reuse scope exceeds analysis-only authorization"
      assert_includes error.message, "no shared component may be claimed approved for reuse"
      assert_includes error.message, "external action must remain unperformed and unauthorized"
    end
  end

  def test_rejects_shared_component_provenance_or_plan_mapping_drift
    with_program_copy do |root|
      mutate_csv(root, :make_component_candidates) do |table|
        table.first["candidate_recipe_ids"] = "MAKE-CAND-048"
      end
      mutate_csv(root, :make_validation_plans) do |table|
        table.first["shared_component_candidate_ids"] = "NONE_IDENTIFIED_FOR_THIS_CANDIDATE"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "candidate Product inventory does not reconcile"
      assert_includes error.message, "source-track provenance does not reconcile"
      assert_includes error.message, "shared-component mapping mismatch"
    end
  end

  def test_rejects_public_ingredient_price_promoted_to_procurement_evidence
    with_program_copy do |root|
      mutate_csv(root, :ingredient_market_evidence) do |table|
        table.first["supplier_quote_status"] = "ACCEPTED_QUOTE"
        table.first["actual_purchase_status"] = "PURCHASED"
        table.first["landed_cost_status"] = "VERIFIED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "supplier quote must remain absent"
      assert_includes error.message, "purchase must remain absent"
      assert_includes error.message, "landed cost must remain unestablished"
    end
  end

  def test_rejects_public_market_row_drift_from_source_markdown
    with_program_copy do |root|
      mutate_csv(root, :ingredient_market_evidence) do |table|
        table.first["candidate_identity"] = "Fabricated SKU"
        table.first["listed_price_text"] = "1"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "public listing does not match the source Markdown row"
    end
  end

  def test_rejects_public_market_geographic_assurance_drift
    with_program_copy do |root|
      mutate_csv(root, :ingredient_market_evidence) do |table|
        table.first["geographic_limitation"] = "HOI AN DELIVERY VERIFIED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "Ingredient market evidence: reviewed content digest mismatch"
    end
  end

  def test_rejects_public_ingredient_scenario_as_verified_cost
    with_program_copy do |root|
      mutate_csv(root, :ingredient_scenarios) do |table|
        table.first["classification"] = "VERIFIED_COST"
        table.first["canonical_cost_use_status"] = "APPROVED_FOR_CANONICAL_COSTING"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "scenario classification mismatch"
      assert_includes error.message, "canonical cost prohibition missing"
    end
  end

  def test_rejects_ingredient_scenario_value_not_derived_from_evidence
    with_program_copy do |root|
      mutate_csv(root, :ingredient_scenarios) do |table|
        table.first["base_reference_vnd_per_unit"] = "165"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "scenario derivation contract mismatch"
      assert_includes error.message, "selected base must be an observed referenced value"
    end
  end

  def test_rejects_ingredient_scenario_limitation_drift
    with_program_copy do |root|
      mutate_csv(root, :ingredient_scenarios) do |table|
        table.first["limitations"] = "NONE; ready for operational use"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "Ingredient scenarios: reviewed content digest mismatch"
    end
  end

  def test_rejects_ingredient_requirement_content_drift
    with_program_copy do |root|
      mutate_csv(root, :ingredient_requirements) do |table|
        table.first["applicable_products"] = "ALL PRODUCTS"
        table.first["conversion_requirements"] = "NONE"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "Ingredient requirements: reviewed content digest mismatch"
    end
  end

  def test_rejects_unit_conversion_rule_content_drift
    with_program_copy do |root|
      mutate_csv(root, :unit_conversions) do |table|
        table.first["conversion_rule"] = "1 kg = 100 g"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "reviewed rule content digest mismatch"
    end
  end

  def test_rejects_packaging_profile_declared_channel_drift
    with_program_copy do |root|
      mutate_csv(root, :packaging_components) do |table|
        table.first["channel"] = "TAKEAWAY"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "profile identity and declared channel mismatch"
    end
  end

  def test_rejects_fabricated_approved_shared_component
    with_program_copy do |root|
      mutate_csv(root, :make_shared_components) do |table|
        table.first["approved_shared_component_ids"] = "FABRICATED-SHARED-COMPONENT"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "no shared component may be claimed approved"
    end
  end

  def test_rejects_fabricated_signed_independent_review
    with_program_copy do |root|
      mutate_csv(root, :independent_review_index) do |table|
        signed_output = table.find { |row| row["index_item_id"] == "CP3-E03-10-SIGNED-OUTPUT" }
        signed_output["current_state"] = "COMPLETED_VERIFIED"
        signed_output["evidence_reference"] = "FABRICATED-SIGNED-REVIEW"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "current state does not match the exact evidence boundary"
      assert_includes error.message, "no signed review output may be claimed"
    end
  end

  def test_rejects_documentation_task_upgraded_to_verified
    with_program_copy do |root|
      mutate_csv(root, :campaign_task_ledger) do |table|
        table.first["task_state"] = "COMPLETED_VERIFIED"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "task state does not match the exact campaign boundary"
    end
  end

  def test_rejects_false_external_activity_completion
    with_program_copy do |root|
      mutate_csv(root, :campaign_task_ledger) do |table|
        external = table.find { |row| row["task_id"] == "X-04" }
        external["task_state"] = "COMPLETED_VERIFIED"
        external["verification_evidence"] = "External work complete"
      end

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "task state does not match the exact campaign boundary"
      assert_includes error.message, "external activity must remain unperformed"
    end
  end

  def test_rejects_authorized_ballot_without_a_recorded_owner_outcome
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:ce03))
      text = path.read.sub(
        "| `CE03-PKG-01R` | Packaging acquisition evidence recording | Gap 30 / documentation governance | `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` |",
        "| `CE03-PKG-01R` | Packaging acquisition evidence recording | Gap 30 / documentation governance | `AUTHORIZED` / `APPROVED` |"
      )
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "every ballot must remain unauthorized"
    end
  end

  def test_rejects_owner_deferred_buy_ballot_returned_to_pending
    with_program_copy do |root|
      path = root.join(Model::CommercialProgramAudit::FILES.fetch(:ce03))
      text = path.read.sub(
        "`NOT_AUTHORIZED` / `OWNER_DEFERRED_2026-12-02`",
        "`NOT_AUTHORIZED` / `PENDING_OWNER_DECISION`"
      )
      path.write(text)

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "must record the exact Owner deferral"
    end
  end

  def test_accepts_complete_provenance_without_treating_evidence_as_canonical
    with_program_copy do |root|
      append_evidence(root, valid_evidence_attributes)

      result = Model::CommercialProgramAudit.new(root: root).call

      assert_equal 1, result.metrics.fetch(:evidence_intake_items)
      assert_equal 0, result.metrics.fetch(:verified_costs)
      assert_equal 0, result.metrics.fetch(:calculable_costs)
    end
  end

  def test_rejects_accepted_evidence_with_incomplete_provenance
    with_program_copy do |root|
      append_evidence(
        root,
        valid_evidence_attributes.merge(
          "event_date" => nil,
          "event_timezone" => nil,
          "received_date" => nil,
          "sha256_digest" => nil,
          "product" => nil,
          "variant" => nil,
          "channel" => nil,
          "branch" => nil,
          "run_or_transaction_reference" => nil,
          "original_or_normalized" => "NORMALIZED",
          "normalization_method" => nil,
          "version" => "2",
          "limitations_unknowns_conflicts" => nil,
          "confidentiality_class" => nil
        )
      )

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "accepted evidence requires event_date"
      assert_includes error.message, "accepted evidence requires a SHA-256 digest"
      assert_includes error.message, "accepted evidence requires product"
      assert_includes error.message, "accepted evidence requires run_or_transaction_reference"
      assert_includes error.message, "normalized accepted evidence requires a normalization method"
      assert_includes error.message, "accepted evidence after version 1 requires a supersedes link"
      assert_includes error.message, "accepted evidence requires limitations_unknowns_conflicts"
    end
  end

  def test_rejects_recording_without_separate_ballot_and_change_manifest
    with_program_copy do |root|
      append_evidence(root, valid_evidence_attributes.merge("recording_status" => "RECORDED"))

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "recorded evidence requires canonical_destination_reference"
      assert_includes error.message, "recorded evidence requires recording_ballot_id"
      assert_includes error.message, "recorded evidence requires change_history_reference"
      assert_includes error.message, "recording ballot must be an exact existing CE-03 control"
      assert_includes error.message, "current CE-03 baseline authorizes no canonical recording"
    end
  end

  def test_rejects_fabricated_recording_ballot_even_with_complete_manifest
    with_program_copy do |root|
      append_evidence(
        root,
        valid_evidence_attributes.merge(
          "recording_status" => "RECORDED",
          "canonical_destination_reference" => "costing.csv/Product/Variant/field",
          "recording_ballot_id" => "CE03-FAKE-999",
          "change_history_reference" => "SYNTHETIC-CHANGE-001"
        )
      )

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      assert_includes error.message, "recording ballot must be an exact existing CE-03 control"
      assert_includes error.message, "current CE-03 baseline authorizes no canonical recording"
    end
  end

  def test_rejects_existing_but_unauthorized_recording_ballot
    with_program_copy do |root|
      append_evidence(
        root,
        valid_evidence_attributes.merge(
          "recording_status" => "RECORDED",
          "canonical_destination_reference" => "costing.csv/Product/Variant/field",
          "recording_ballot_id" => "CE03-PKG-01R",
          "change_history_reference" => "SYNTHETIC-CHANGE-002"
        )
      )

      error = assert_raises(Model::ProgramAuditFailure) do
        Model::CommercialProgramAudit.new(root: root).call
      end
      refute_includes error.message, "recording ballot must be an exact existing CE-03 control"
      assert_includes error.message, "current CE-03 baseline authorizes no canonical recording"
    end
  end

  private

  def with_program_copy
    Dir.mktmpdir("commercial-program-audit") do |directory|
      root = Pathname(directory)
      Model::CommercialProgramAudit::FILES.each_value do |relative|
        destination = root.join(relative)
        FileUtils.mkdir_p(destination.dirname)
        FileUtils.cp(ROOT.join(relative), destination)
      end
      yield root
    end
  end

  def mutate_csv(root, key)
    path = root.join(Model::CommercialProgramAudit::FILES.fetch(key))
    table = CSV.read(path, headers: true)
    yield table
    CSV.open(path, "w", write_headers: true, headers: table.headers) do |csv|
      table.each { |row| csv << row }
    end
  end

  def append_evidence(root, attributes)
    mutate_csv(root, :evidence_intake) do |table|
      table << CSV::Row.new(table.headers, table.headers.map { |header| attributes[header] })
    end
  end

  def valid_evidence_attributes
    {
      "evidence_id" => "EV-TEST-001",
      "gap_id" => "29",
      "lane_id" => "LANE-7",
      "claim" => "Exact packaging fit source",
      "product" => "Cà phê đen",
      "variant" => "Một cỡ",
      "channel" => "Takeaway",
      "branch" => "First Branch",
      "run_or_transaction_reference" => "RUN-TEST-001",
      "evidence_class" => "PHYSICAL_OBSERVATION",
      "provider_or_attester" => "Authorized tester",
      "provider_authority_basis" => "TEST-FIXTURE-AUTHORITY",
      "event_date" => "2026-12-01",
      "event_timezone" => "Asia/Ho_Chi_Minh",
      "received_date" => "2026-12-01",
      "original_source_location" => "restricted://test-fixture/original",
      "sha256_digest" => "a" * 64,
      "original_or_normalized" => "ORIGINAL",
      "version" => "1",
      "limitations_unknowns_conflicts" => "NONE_RECORDED_FOR_TEST_FIXTURE",
      "confidentiality_class" => "INTERNAL_TEST_FIXTURE",
      "reviewer" => "Authorized reviewer",
      "review_date" => "2026-12-01",
      "disposition" => "ACCEPTED",
      "disposition_reason" => "Complete synthetic provenance fixture",
      "recording_status" => "NOT_RECORDED"
    }
  end
end

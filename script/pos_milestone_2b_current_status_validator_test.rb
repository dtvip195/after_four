#!/usr/bin/env ruby

require "minitest/autorun"

require_relative "pos_milestone_2b_current_status_validator"

class PosMilestone2BCurrentStatusValidatorTest < Minitest::Test
  MERGE_SHA = "8a3b75efbca9ff5d17b5b50d4e9b5482e664373e"

  def test_accepts_exact_current_integration_declarations_and_historical_references
    assert_empty validator_errors
  end

  def test_rejects_a_stale_current_pos_verdict
    stale_status = pos_status.sub(
      "POS_2B_READ_API_INTEGRATED_AND_POST_MERGE_VERIFIED",
      "POS_2B_READ_API_IMPLEMENTED_AND_LOCALLY_VERIFIED — PR_INTEGRATION_PENDING"
    )

    assert validator_errors(pos_status: stale_status).any? { |error| error.include?("Current verdict") }
  end

  def test_rejects_a_current_milestone_that_still_claims_feature_branch_only_implementation
    stale_status = pos_status.sub(
      "Milestone 2B — Trusted Branch-Scoped Read-Only API Integrated into `development`; " \
        "Production Activation Not Granted",
      "Milestone 2B — Trusted Branch-Scoped Read-Only API Implemented on Feature Branch; " \
        "Integration and Production Activation Not Granted"
    )

    assert validator_errors(pos_status: stale_status).any? { |error| error.include?("Current milestone") }
  end

  def test_rejects_a_project_register_snapshot_that_still_describes_integration_as_pending
    stale_register = project_register.sub(
      "2026-12-03 post-merge verification on synchronized `development` at `#{MERGE_SHA}` after PR #180",
      "2026-12-03 feature work awaiting PR #180 integration"
    )

    assert validator_errors(project_register: stale_register).any? { |error| error.include?("Snapshot") }
  end

  private

  def validator_errors(pos_status: self.pos_status, project_register: self.project_register)
    PosMilestone2BCurrentStatusValidator.validate(
      pos_status: pos_status,
      project_register: project_register
    )
  end

  def pos_status
    <<~MARKDOWN
      # POS status

      **Current milestone:** Milestone 2B — Trusted Branch-Scoped Read-Only API Integrated into `development`; Production Activation Not Granted

      **Current integration:** PR #180 merged as `#{MERGE_SHA}` into `development`

      **Current verdict:** `POS_2B_READ_API_INTEGRATED_AND_POST_MERGE_VERIFIED — MUTATIONS_AND_PRODUCTION_ACTIVATION_NOT_AUTHORIZED`

      > Historical record: `PR_INTEGRATION_PENDING` was accurate on the feature branch.
    MARKDOWN
  end

  def project_register
    <<~MARKDOWN
      # Project register

      **Snapshot:** 2026-12-03 post-merge verification on synchronized `development` at `#{MERGE_SHA}` after PR #180

      **POS Milestone 2B integration:** PR #180 merged as `#{MERGE_SHA}` into `development`

      Historical provenance: the feature branch once awaited PR integration.
    MARKDOWN
  end
end

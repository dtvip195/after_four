#!/usr/bin/env ruby

require "minitest/autorun"

require_relative "pos_milestone_2b_current_status_validator"

class PosMilestone2BCurrentStatusValidatorTest < Minitest::Test
  POS_2B_MERGE_SHA = "8a3b75efbca9ff5d17b5b50d4e9b5482e664373e"
  POS_2C_MERGE_SHA = "e79c839c3f4adce82704b65cb0572f341feafd45"
  DEVELOPMENT_BASE_SHA = "522a145be1c357bea2ff683b6e509c4f8a59520d"

  def test_accepts_exact_current_integration_declarations_and_historical_references
    assert_empty validator_errors
  end

  def test_rejects_a_stale_current_pos_verdict
    stale_status = pos_status_fixture.sub(
      "POS_2D_ORDER_OPERATIONS_IMPLEMENTED — INTEGRATION_AND_PRODUCTION_ACTIVATION_PENDING",
      "POS_2D_ORDER_OPERATIONS_SCOPE_REBASELINED — IMPLEMENTATION_NOT_AUTHORIZED"
    )

    assert validator_errors(pos_status: stale_status).any? { |error| error.include?("Current verdict") }
  end

  def test_rejects_a_current_milestone_that_still_claims_feature_branch_only_implementation
    stale_status = pos_status_fixture.sub(
      "Milestone 2D — Order Operations Implemented; Integration and Production Activation Pending",
      "Milestone 2D — Order Operations Scope Rebaselined; Implementation Not Authorized"
    )

    assert validator_errors(pos_status: stale_status).any? { |error| error.include?("Current milestone") }
  end

  def test_rejects_a_project_register_snapshot_that_still_describes_integration_as_pending
    stale_register = project_register_fixture.sub(
      "2026-12-04 on synchronized `development` at `#{DEVELOPMENT_BASE_SHA}`",
      "2026-12-03 feature work awaiting PR #180 integration"
    )

    assert validator_errors(project_register: stale_register).any? { |error| error.include?("Snapshot") }
  end

  private

  def validator_errors(pos_status: nil, project_register: nil)
    PosMilestone2BCurrentStatusValidator.validate(
      pos_status: pos_status || pos_status_fixture,
      project_register: project_register || project_register_fixture
    )
  end

  def pos_status_fixture
    <<~MARKDOWN
      # POS status

      **Current milestone:** Milestone 2D — Order Operations Implemented; Integration and Production Activation Pending

      **Current integration:** POS 2B PR #180 is integrated; POS 2C PRs #183–#187 are integrated through merge `#{POS_2C_MERGE_SHA}`

      **Current verdict:** `POS_2D_ORDER_OPERATIONS_IMPLEMENTED — INTEGRATION_AND_PRODUCTION_ACTIVATION_PENDING`

      > Historical record: `PR_INTEGRATION_PENDING` was accurate on the feature branch.
    MARKDOWN
  end

  def project_register_fixture
    <<~MARKDOWN
      # Project register

      **Snapshot:** 2026-12-04 on synchronized `development` at `#{DEVELOPMENT_BASE_SHA}`

      **POS Milestone 2B integration:** PR #180 merged as `#{POS_2B_MERGE_SHA}` into `development`

      **POS Milestone 2C integration:** PR #183 merged the Catalog foundation as `9d730297698626cd9217377dd2da3cdcd8a70977`; PRs #184 through #187 integrated its security, integrity, audit, DDD and populated-migration remediations, ending with PR #187 merge `#{POS_2C_MERGE_SHA}`

      **POS Milestone 2D roadmap state:** `ORDER_OPERATIONS_IMPLEMENTED — PR_PENDING_INTEGRATION`

      Historical provenance: the feature branch once awaited PR integration.
    MARKDOWN
  end
end

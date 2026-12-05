#!/usr/bin/env ruby

require "minitest/autorun"

require_relative "pos_milestone_2b_current_status_validator"

class PosMilestone2BCurrentStatusValidatorTest < Minitest::Test
  POS_2B_MERGE_SHA = "8a3b75efbca9ff5d17b5b50d4e9b5482e664373e"
  POS_2C_MERGE_SHA = "e79c839c3f4adce82704b65cb0572f341feafd45"
  DEVELOPMENT_BASE_SHA = "99e4f76b8127f6374f13bf5a3040373f13cf06ce"

  def test_accepts_exact_current_integration_declarations_and_historical_references
    assert_empty validator_errors
  end

  def test_rejects_a_stale_current_pos_verdict
    stale_status = pos_status_fixture.sub(
      "POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED",
      "POS_2E_IMPLEMENTATION_AUTHORIZED — PHASE_0_ARCHITECTURE_COMPLETE"
    )

    assert validator_errors(pos_status: stale_status).any? { |error| error.include?("Current verdict") }
  end

  def test_rejects_a_current_milestone_that_still_claims_pr_195_is_pending
    stale_status = pos_status_fixture.sub(
      "Milestone 2E — Preparation & Kitchen Execution; PR #195 authority completion integrated",
      "Milestone 2E — Preparation & Kitchen Execution; PR #194 integrated, authority-completion candidate pending review"
    )

    assert validator_errors(pos_status: stale_status).any? { |error| error.include?("Current milestone") }
  end

  def test_rejects_a_project_register_snapshot_that_still_describes_integration_as_pending
    stale_register = project_register_fixture.sub(
      "2026-12-05 on synchronized `development` at `#{DEVELOPMENT_BASE_SHA}`",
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

      **Current milestone:** Milestone 2E — Preparation & Kitchen Execution; PR #195 authority completion integrated

      **Current integration:** POS 2B, POS 2C, POS 2D, and POS 2E through PR #195 are integrated at verified `development` `#{DEVELOPMENT_BASE_SHA}`

      **Current verdict:** `POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED`

      > Historical record: `PR_INTEGRATION_PENDING` was accurate on the feature branch.
    MARKDOWN
  end

  def project_register_fixture
    <<~MARKDOWN
      # Project register

      **Snapshot:** 2026-12-05 on synchronized `development` at `#{DEVELOPMENT_BASE_SHA}`

      **POS Milestone 2B integration:** PR #180 merged as `#{POS_2B_MERGE_SHA}` into `development`

      **POS Milestone 2C integration:** PR #183 merged the Catalog foundation as `9d730297698626cd9217377dd2da3cdcd8a70977`; PRs #184 through #187 integrated its security, integrity, audit, DDD and populated-migration remediations, ending with PR #187 merge `#{POS_2C_MERGE_SHA}`

      **POS Milestone 2D roadmap state:** `ORDER_OPERATIONS_IMPLEMENTED_AND_INTEGRATED`

      **POS Milestone 2E roadmap state:** `POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED`

      Historical provenance: the feature branch once awaited PR integration.
    MARKDOWN
  end
end

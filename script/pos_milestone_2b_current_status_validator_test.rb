#!/usr/bin/env ruby

require "minitest/autorun"

require_relative "pos_milestone_2b_current_status_validator"

class PosMilestone2BCurrentStatusValidatorTest < Minitest::Test
  POS_2B_MERGE_SHA = "8a3b75efbca9ff5d17b5b50d4e9b5482e664373e"
  POS_2C_MERGE_SHA = "e79c839c3f4adce82704b65cb0572f341feafd45"
  POS_2F_STARTING_BASE_SHA = "3128464923cb850247a65047b941ecf3b80e048a"
  POS_2F_IMPLEMENTATION_CHECKPOINT = "48071fd"

  def test_accepts_exact_current_integration_declarations_and_historical_references
    assert_empty validator_errors
  end

  def test_rejects_a_stale_current_pos_verdict
    stale_status = pos_status_fixture.sub(
      "POS_2F_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED",
      "POS_2F_IMPLEMENTATION_AUTHORIZED — VERIFICATION_NOT_STARTED"
    )

    assert validator_errors(pos_status: stale_status).any? { |error| error.include?("Current verdict") }
  end

  def test_rejects_a_current_milestone_that_still_claims_pos_2e
    stale_status = pos_status_fixture.sub(
      "Milestone 2F — Payment & Settlement; engineering complete with recorded limitations",
      "Milestone 2E — Preparation & Kitchen Execution; PR #195 authority completion integrated"
    )

    assert validator_errors(pos_status: stale_status).any? { |error| error.include?("Current milestone") }
  end

  def test_rejects_a_project_register_snapshot_that_still_describes_integration_as_pending
    stale_register = project_register_fixture.sub(
      "2026-12-06 on `development`; POS 2F starts from verified baseline `#{POS_2F_STARTING_BASE_SHA}` and has verified implementation checkpoint `#{POS_2F_IMPLEMENTATION_CHECKPOINT}`",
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

      **Current milestone:** Milestone 2F — Payment & Settlement; engineering complete with recorded limitations

      **Current integration:** POS 2B through POS 2E remain integrated; POS 2F source is implemented directly on `development` from baseline `#{POS_2F_STARTING_BASE_SHA}` through verified implementation checkpoint `#{POS_2F_IMPLEMENTATION_CHECKPOINT}`

      **Current verdict:** `POS_2F_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED`

      > Historical record: `PR_INTEGRATION_PENDING` was accurate on the feature branch.
    MARKDOWN
  end

  def project_register_fixture
    <<~MARKDOWN
      # Project register

      **Snapshot:** 2026-12-06 on `development`; POS 2F starts from verified baseline `#{POS_2F_STARTING_BASE_SHA}` and has verified implementation checkpoint `#{POS_2F_IMPLEMENTATION_CHECKPOINT}`

      **POS Milestone 2B integration:** PR #180 merged as `#{POS_2B_MERGE_SHA}` into `development`

      **POS Milestone 2C integration:** PR #183 merged the Catalog foundation as `9d730297698626cd9217377dd2da3cdcd8a70977`; PRs #184 through #187 integrated its security, integrity, audit, DDD and populated-migration remediations, ending with PR #187 merge `#{POS_2C_MERGE_SHA}`

      **POS Milestone 2D roadmap state:** `ORDER_OPERATIONS_IMPLEMENTED_AND_INTEGRATED`

      **POS Milestone 2E roadmap state:** `POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED`

      **POS Milestone 2F roadmap state:** `POS_2F_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED`

      Historical provenance: the feature branch once awaited PR integration.
    MARKDOWN
  end
end

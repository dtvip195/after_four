# frozen_string_literal: true

class PosMilestone2BCurrentStatusValidator
  POS_2B_MERGE_SHA = "8a3b75efbca9ff5d17b5b50d4e9b5482e664373e"
  POS_2C_MERGE_SHA = "e79c839c3f4adce82704b65cb0572f341feafd45"
  DEVELOPMENT_BASE_SHA = "99e4f76b8127f6374f13bf5a3040373f13cf06ce"

  EXPECTED_DECLARATIONS = {
    pos_status: {
      "Current milestone" =>
        "Milestone 2E — Preparation & Kitchen Execution; PR #195 authority completion integrated",
      "Current integration" =>
        "POS 2B, POS 2C, POS 2D, and POS 2E through PR #195 are integrated " \
          "at verified `development` `#{DEVELOPMENT_BASE_SHA}`",
      "Current verdict" =>
        "`POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — " \
          "NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED`"
    },
    project_register: {
      "Snapshot" =>
        "2026-12-05 on synchronized `development` at `#{DEVELOPMENT_BASE_SHA}`",
      "POS Milestone 2B integration" =>
        "PR #180 merged as `#{POS_2B_MERGE_SHA}` into `development`",
      "POS Milestone 2C integration" =>
        "PR #183 merged the Catalog foundation as `9d730297698626cd9217377dd2da3cdcd8a70977`; " \
          "PRs #184 through #187 integrated its security, integrity, audit, DDD and populated-migration " \
          "remediations, ending with PR #187 merge `#{POS_2C_MERGE_SHA}`",
      "POS Milestone 2D roadmap state" => "`ORDER_OPERATIONS_IMPLEMENTED_AND_INTEGRATED`",
      "POS Milestone 2E roadmap state" =>
        "`POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — " \
          "NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED`"
    }
  }.freeze

  DOCUMENT_NAMES = {
    pos_status: "docs/architecture/after_four_pos_business_features_status.md",
    project_register: "docs/architecture/after_four_project_status_and_milestone_register.md"
  }.freeze

  def self.validate(pos_status:, project_register:)
    documents = { pos_status: pos_status, project_register: project_register }

    EXPECTED_DECLARATIONS.each_with_object([]) do |(document_key, declarations), errors|
      declarations.each do |label, expected_value|
        pattern = /^\*\*#{Regexp.escape(label)}:\*\*\s+(.+?)\s*$/
        values = documents.fetch(document_key).scan(pattern).flatten
        document_name = DOCUMENT_NAMES.fetch(document_key)

        if values.length != 1
          errors << "#{document_name}: expected exactly one #{label} declaration, found #{values.length}"
        elsif values.first != expected_value
          errors << "#{document_name}: #{label} must be #{expected_value.inspect}, got #{values.first.inspect}"
        end
      end
    end
  end

  private_class_method :new
end

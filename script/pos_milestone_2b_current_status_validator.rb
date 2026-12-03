# frozen_string_literal: true

class PosMilestone2BCurrentStatusValidator
  MERGE_SHA = "8a3b75efbca9ff5d17b5b50d4e9b5482e664373e"

  EXPECTED_DECLARATIONS = {
    pos_status: {
      "Current milestone" =>
        "Milestone 2B — Trusted Branch-Scoped Read-Only API Integrated into `development`; " \
          "Production Activation Not Granted",
      "Current integration" => "PR #180 merged as `#{MERGE_SHA}` into `development`",
      "Current verdict" =>
        "`POS_2B_READ_API_INTEGRATED_AND_POST_MERGE_VERIFIED — " \
          "MUTATIONS_AND_PRODUCTION_ACTIVATION_NOT_AUTHORIZED`"
    },
    project_register: {
      "Snapshot" =>
        "2026-12-03 post-merge verification on synchronized `development` at `#{MERGE_SHA}` after PR #180",
      "POS Milestone 2B integration" => "PR #180 merged as `#{MERGE_SHA}` into `development`"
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

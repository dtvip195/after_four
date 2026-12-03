module Catalog
  module Domain
    module Services
      class LifecyclePolicy
        TRANSITIONS = {
          "draft" => %w[active archived],
          "active" => %w[inactive archived],
          "inactive" => %w[active archived],
          "archived" => %w[inactive]
        }.freeze

        def self.allowed?(from:, to:)
          TRANSITIONS.fetch(from, []).include?(to)
        end

        def self.target_for(action)
          {
            activate: "active",
            deactivate: "inactive",
            archive: "archived",
            restore: "inactive"
          }.fetch(action)
        end

        def self.reason_required?(action)
          %i[deactivate archive restore].include?(action)
        end
      end
    end
  end
end

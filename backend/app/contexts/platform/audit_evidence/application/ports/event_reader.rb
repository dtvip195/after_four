module Platform
  module AuditEvidence
    module Application
      module Ports
        module EventReader
          class Unavailable < StandardError; end

          def read_page(organization_reference:, cursor:, limit:)
            raise NotImplementedError
          end

          def read_bounded_range(organization_reference:, from_recorded_at:, through_recorded_at:, maximum:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end

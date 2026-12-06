module Platform
  module Administration
    module Application
      module Ports
        module AuditTrail
          def recent(limit:)
            raise NotImplementedError
          end

          def list(action: nil, actor_type: nil, outcome: nil, limit: 100)
            raise NotImplementedError
          end

          def actions(actions:, limit: 1_000)
            raise NotImplementedError
          end

          def append(attributes:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end

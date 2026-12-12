module Platform
  module Administration
    module Application
      module Ports
        module RootAuthorization
          def trusted?(_context)
            raise NotImplementedError
          end

          def step_up_satisfied?(context:, action_code:, target_id: nil)
            raise NotImplementedError
          end

          def step_up_reference(context:, action_code:, target_id: nil)
            raise NotImplementedError
          end
        end
      end
    end
  end
end

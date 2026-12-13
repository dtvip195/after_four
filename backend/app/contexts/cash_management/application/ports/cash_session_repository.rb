module CashManagement
  module Application
    module Ports
      module CashSessionRepository
        def current(**)
          raise NotImplementedError
        end

        def open(**)
          raise NotImplementedError
        end

        def count(**)
          raise NotImplementedError
        end

        def close(**)
          raise NotImplementedError
        end

        def force_close(**)
          raise NotImplementedError
        end

        def dispose(**)
          raise NotImplementedError
        end

        def request_handover(**)
          raise NotImplementedError
        end

        def accept_handover(**)
          raise NotImplementedError
        end

        def authorize_movement(**)
          raise NotImplementedError
        end

        def execute_movement(**)
          raise NotImplementedError
        end
      end
    end
  end
end

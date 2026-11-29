module Platform
  module AuditEvidence
    module Domain
      class HumanActorEvidence
        attr_reader :user_id, :session_id

        def initialize(user_id:, session_id:)
          @user_id = UuidReference.new(user_id)
          @session_id = session_id && UuidReference.new(session_id)
          freeze
        end
      end
    end
  end
end

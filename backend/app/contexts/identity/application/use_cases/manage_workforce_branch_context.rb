module Identity
  module Application
    module UseCases
      class ManageWorkforceBranchContext
        def initialize(membership_reader:, session_store:)
          @membership_reader = membership_reader
          @session_store = session_store
        end

        def list(context:)
          return [] unless trusted_brand_context?(context)

          membership_reader.active_for(
            user_id: context.user_id,
            brand_id: context.brand_id
          )
        end

        def state(context:)
          return unless trusted_brand_context?(context)

          session_store.branch_context(session_id: context.session_id)
        end

        def select(context:, cookie_value:, membership_id:, expected_version:)
          return { status: :denied } unless trusted_brand_context?(context)
          return { status: :denied } unless Contracts::SafeFailureReference.valid_value?(membership_id)
          return { status: :denied } unless expected_version.is_a?(Integer) && expected_version >= 0
          eligible = list(context:).any? { |membership| membership.fetch(:id) == membership_id }
          return { status: :denied } unless eligible

          session_store.select_branch(cookie_value:, membership_id:, expected_version:)
        end

        private

        attr_reader :membership_reader, :session_store

        def trusted_brand_context?(context)
          Contracts::TrustedAuthorizationContext.trusted?(context) && context.brand_id.present?
        end
      end
    end
  end
end

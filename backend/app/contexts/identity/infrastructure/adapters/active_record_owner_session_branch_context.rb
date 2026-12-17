module Identity
  module Infrastructure
    module Adapters
      class ActiveRecordOwnerSessionBranchContext
        include Application::Ports::OwnerSessionBranchContext

        Session = Persistence::OwnerAuthenticationSessionRecord

        def select(context:, branch_id:)
          return false unless Application::Contracts::TrustedOwnerContext.trusted?(context)
          return false unless Application::Contracts::SafeFailureReference.valid_value?(branch_id)

          Session.transaction do
            session = Session.lock.includes(:owner_identity, :owner_brand_assignment).find_by(
              id: context.session_id,
              owner_identity_id: context.owner_identity_id,
              owner_brand_assignment_id: context.owner_brand_assignment_id,
              brand_id: context.brand_id,
              security_version: context.security_version,
              revoked_at: nil
            )
            break false unless active_session_context?(session, context)

            session.update!(selected_branch_id: branch_id)
            true
          end
        rescue ActiveRecord::ActiveRecordError
          false
        end

        private

        def active_session_context?(session, context)
          return false unless session && session.idle_expires_at > Time.current &&
            session.absolute_expires_at > Time.current

          owner = session.owner_identity
          assignment = session.owner_brand_assignment
          owner.status == "active" && owner.security_version == context.security_version &&
            assignment.status == "active" && assignment.brand_id == context.brand_id
        end
      end
    end
  end
end

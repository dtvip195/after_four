module Identity
  module Infrastructure
    module Adapters
      class ActiveRecordOwnerSessionBranchContext
        include Application::Ports::OwnerSessionBranchContext

        Session = Persistence::OwnerAuthenticationSessionRecord

        def state(context:)
          return unless Application::Contracts::TrustedOwnerContext.trusted?(context)

          row = Session.where(
            id: context.session_id,
            owner_identity_id: context.owner_identity_id,
            owner_brand_assignment_id: context.owner_brand_assignment_id,
            brand_id: context.brand_id,
            security_version: context.security_version,
            revoked_at: nil
          ).pick(:selected_branch_id, :branch_context_version)
          row && { branch_id: row[0]&.to_s, version: row[1] }
        end

        def select(context:, branch_id:, expected_version:)
          return { status: :denied } unless Application::Contracts::TrustedOwnerContext.trusted?(context)
          return { status: :denied } unless Application::Contracts::SafeFailureReference.valid_value?(branch_id)
          return { status: :denied } unless expected_version.is_a?(Integer) && expected_version >= 0

          Session.transaction do
            session = Session.lock.includes(:owner_identity, :owner_brand_assignment).find_by(
              id: context.session_id,
              owner_identity_id: context.owner_identity_id,
              owner_brand_assignment_id: context.owner_brand_assignment_id,
              brand_id: context.brand_id,
              security_version: context.security_version,
              revoked_at: nil
            )
            break({ status: :denied }) unless active_session_context?(session, context)
            if session.branch_context_version != expected_version
              break({
                status: :stale,
                branch_id: session.selected_branch_id&.to_s,
                version: session.branch_context_version
              })
            end

            session.update!(
              selected_branch_id: branch_id,
              branch_context_version: expected_version + 1
            )
            { status: :selected, branch_id:, version: expected_version + 1 }
          end
        rescue ActiveRecord::ActiveRecordError
          { status: :denied }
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

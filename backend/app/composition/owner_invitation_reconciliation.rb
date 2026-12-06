require "securerandom"

class OwnerInvitationReconciliation
  POLICY_VERSION = "owner-invitation-lifecycle-v1"

  def initialize(
    identity_gateway: IdentityAdministrationComposition.gateway,
    audit_trail: PlatformAdministrationPersistenceComposition.audit_trail,
    transaction_boundary: PlatformAdministrationPersistenceComposition.transaction_boundary
  )
    @identity_gateway = identity_gateway
    @audit_trail = audit_trail
    @transaction_boundary = transaction_boundary
  end

  def reconcile_due!(now: Time.current, limit: 200, brand_id: nil, owner_identity_id: nil)
    transaction_boundary.call do
      identity_gateway.expire_owner_invitations(
        now:,
        limit:,
        brand_id:,
        owner_identity_id:
      ).each do |expiration|
        audit_trail.append(attributes: {
          actor_type: "system",
          actor_id: nil,
          session_id: nil,
          action: "owner.invitation.expired",
          target_type: "owner_invitation",
          target_id: expiration.invitation_id,
          outcome: "revoked",
          correlation_id: SecureRandom.uuid,
          policy_version: POLICY_VERSION,
          metadata: {
            brand_id: expiration.brand_id,
            owner_identity_id: expiration.owner_identity_id,
            membership_id: expiration.membership_id,
            reason_code: "owner_invitation_expired"
          },
          occurred_at: expiration.expired_at,
          recorded_at: now
        })
      end
    end
  end

  private

  attr_reader :identity_gateway, :audit_trail, :transaction_boundary
end

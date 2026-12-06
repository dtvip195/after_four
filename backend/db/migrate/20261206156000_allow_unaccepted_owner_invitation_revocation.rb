class AllowUnacceptedOwnerInvitationRevocation < ActiveRecord::Migration[8.1]
  CONSTRAINT = "brand_owner_memberships_lifecycle_interval"

  def up
    replace_lifecycle_constraint(allow_unaccepted_revocation: true)
  end

  def down
    replace_lifecycle_constraint(allow_unaccepted_revocation: false)
  end

  private

  def replace_lifecycle_constraint(allow_unaccepted_revocation:)
    remove_check_constraint :brand_owner_memberships, name: CONSTRAINT
    revoked_rule = if allow_unaccepted_revocation
      "(status = 'revoked' AND ended_at IS NOT NULL AND (effective_from IS NOT NULL OR " \
        "(owner_invitation_id IS NOT NULL AND effective_from IS NULL AND " \
        "end_reason = 'Owner invitation expired without acceptance')))"
    else
      "(status = 'revoked' AND effective_from IS NOT NULL AND ended_at IS NOT NULL)"
    end
    expression =
      "(status = 'invited' AND effective_from IS NULL AND ended_at IS NULL) OR " \
      "(status IN ('active', 'suspended') AND effective_from IS NOT NULL AND ended_at IS NULL) OR " \
      "(status = 'departed' AND effective_from IS NOT NULL AND ended_at IS NOT NULL) OR " \
      "#{revoked_rule}"
    add_check_constraint :brand_owner_memberships, expression,
      name: CONSTRAINT
  end
end

class EnableOwnerBusinessAccessInvitation < ActiveRecord::Migration[8.1]
  def up
    remove_check_constraint :workforce_access_invitations,
      name: "workforce_invitations_role_allowed"
    add_check_constraint :workforce_access_invitations,
      "role_code IN ('owner', 'branch_manager', 'staff')",
      name: "workforce_invitations_role_allowed"
    add_index :workforce_access_invitations,
      "brand_id, lower(email)",
      unique: true,
      where: "role_code = 'owner' AND status = 'pending'",
      name: "uq_workforce_owner_invitation_pending"
  end

  def down
    remove_index :workforce_access_invitations,
      name: "uq_workforce_owner_invitation_pending"
    remove_check_constraint :workforce_access_invitations,
      name: "workforce_invitations_role_allowed"
    add_check_constraint :workforce_access_invitations,
      "role_code IN ('branch_manager', 'staff')",
      name: "workforce_invitations_role_allowed"
  end
end

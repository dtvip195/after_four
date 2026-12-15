class RelaxLegacyOwnerWebauthnIdentity < ActiveRecord::Migration[8.1]
  def change
    change_column_null :owner_identities, :email, true
    change_column_null :owner_identities, :webauthn_user_handle, true
  end
end

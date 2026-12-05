class EnforceOwnerRefundApproval < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    execute "LOCK TABLE public.payment_refund_approvals IN SHARE ROW EXCLUSIVE MODE"
    add_check_constraint :payment_refund_approvals,
      "authority_kind = 'owner'",
      name: "payment_refund_approvals_owner_authority",
      validate: false
    validate_check_constraint :payment_refund_approvals,
      name: "payment_refund_approvals_owner_authority"
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Owner-only Refund approval authority must be retained"
  end
end

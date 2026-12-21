# Cross-context read adapter for the bounded operational anomaly projection.
# The Operations application query consumes this contract without knowing
# persistence classes from Orders, Identity, Cash Management or Print Jobs.
class OperationalAnomaliesReadAdapter
  def cancellations(brand_id:, branch_id:, since:)
    Orders::Infrastructure::Persistence::OrderCancellationCaseRecord
      .where(brand_id:, branch_id:)
      .where(created_at: since..)
      .group(:requested_by_actor_id)
      .count
  end

  def reprints(brand_id:, branch_id:, since:)
    Operations::Infrastructure::Persistence::PrintJobRecord
      .where(brand_id:, branch_id:)
      .where(created_at: since..)
      .where.not(original_print_job_id: nil)
      .group(:requested_by_actor_id)
      .count
  end

  def expired_drafts(branch_id:, since:)
    Orders::Infrastructure::Persistence::OrderRecord
      .where(branch_id:, status: "expired")
      .where(expired_at: since..)
      .group(:created_by_actor_id)
      .count
  end

  def cash_variances(brand_id:, branch_id:, since:)
    CashManagement::Infrastructure::Persistence::CashSessionRecord
      .where(brand_id:, branch_id:)
      .where(updated_at: since..)
      .where.not(variance_amount: nil)
      .where.not(variance_amount: 0)
      .group(:custodian_actor_id)
      .count
  end

  def actor_names(brand_id:, actor_ids:)
    return {} if actor_ids.empty?

    Identity::Infrastructure::Persistence::UserRecord
      .where(brand_id:, id: actor_ids)
      .pluck(:id, :account_name)
      .to_h { |id, name| [ id.to_s, name.to_s ] }
  end
end

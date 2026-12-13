class CustomerLoyaltyOperations
  Result = Data.define(:data, :replayed)

  def initialize(
    customer_repository: Customers::Infrastructure::Persistence::ActiveRecordRepository.new,
    loyalty_repository: Loyalty::Infrastructure::Persistence::ActiveRecordRepository.new,
    order_gateway: CustomerOrderGatewayAdapter.new,
    history_reader: CustomerPurchaseHistoryAdapter.new,
    clock: -> { Time.current }
  )
    @customer_repository = customer_repository
    @loyalty_repository = loyalty_repository
    @order_gateway = order_gateway
    @history_reader = history_reader
    @clock = clock
  end

  def register(authorization:, attributes:, idempotency_key:)
    authorize_customer!(authorization, :register)
    now = clock.call
    data = replayed = nil
    ActiveRecord::Base.transaction do
      branch = branch!(authorization)
      data, replayed = customer_repository.register(
        organization_id: authorization.organization_id,
        brand_id: branch.brand_id,
        branch_id: authorization.branch_id,
        actor_id: authorization.actor_id,
        attributes: attributes,
        idempotency_key: idempotency_key,
        now: now
      )
      loyalty_repository.ensure_account(
        customer: customer_repository.profile_for_operation(
          organization_id: authorization.organization_id, customer_id: data.fetch(:id)
        ),
        now: now
      )
    end
    Result.new(data: data, replayed: replayed)
  end

  def search(authorization:, query:)
    authorize_customer!(authorization, :read)
    Result.new(data: customer_repository.search(
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      actor_id: authorization.actor_id,
      query: query,
      now: clock.call
    ), replayed: false)
  end

  def profile(authorization:, customer_id:, reveal_contact: false)
    authorize_customer!(authorization, reveal_contact ? :manage : :read)
    customer = customer_repository.find(
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      actor_id: authorization.actor_id,
      customer_id: customer_id,
      now: clock.call,
      reveal_contact: reveal_contact
    )
    loyalty = loyalty_repository.snapshot(
      organization_id: authorization.organization_id, customer_id: customer_id
    )
    Result.new(data: customer.merge(loyalty: loyalty), replayed: false)
  end

  def purchase_history(authorization:, customer_id:)
    authorize_customer!(authorization, :read)
    customer_repository.profile_for_operation(
      organization_id: authorization.organization_id, customer_id: customer_id
    )
    Result.new(data: history_reader.call(authorization: authorization, customer_id: customer_id), replayed: false)
  end

  def correct(authorization:, customer_id:, attributes:, expected_version:)
    authorize_customer!(authorization, :manage)
    Result.new(data: customer_repository.correct(
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      actor_id: authorization.actor_id,
      customer_id: customer_id,
      attributes: attributes,
      expected_version: expected_version,
      now: clock.call
    ), replayed: false)
  end

  def record_consent(authorization:, customer_id:, attributes:, idempotency_key:)
    authorize_customer!(authorization, :service)
    data, replayed = customer_repository.record_consent(
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      actor_id: authorization.actor_id,
      customer_id: customer_id,
      purpose_code: attributes.fetch(:purpose_code),
      decision: attributes.fetch(:decision),
      notice_version: attributes.fetch(:notice_version),
      collection_context: attributes.fetch(:collection_context),
      idempotency_key: idempotency_key,
      now: clock.call
    )
    Result.new(data: data, replayed: replayed)
  rescue KeyError
    raise Customers::Domain::Errors::RuleViolation.new("invalid_request", "Consent request is invalid")
  end

  def add_note(authorization:, customer_id:, note:, idempotency_key:)
    authorize_customer!(authorization, :service)
    data, replayed = customer_repository.add_note(
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      actor_id: authorization.actor_id,
      customer_id: customer_id,
      note: note,
      idempotency_key: idempotency_key,
      now: clock.call
    )
    Result.new(data: data, replayed: replayed)
  end

  def open_privacy_case(authorization:, customer_id:, request_type:, idempotency_key:)
    authorize_customer!(authorization, :service)
    data, replayed = customer_repository.open_privacy_case(
      organization_id: authorization.organization_id,
      actor_id: authorization.actor_id,
      customer_id: customer_id,
      request_type: request_type,
      policy_code: "vietnam-personal-data-rights-review-v1",
      idempotency_key: idempotency_key,
      now: clock.call
    )
    Result.new(data: data, replayed: replayed)
  end

  def decide_privacy_case(authorization:, customer_id:, case_id:, decision:, verification_state:,
    reason:, expected_version:)
    authorize_customer!(authorization, :manage)
    Result.new(data: customer_repository.decide_privacy_case(
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      actor_id: authorization.actor_id,
      customer_id: customer_id,
      case_id: case_id,
      decision: decision,
      verification_state: verification_state,
      reason: reason,
      expected_version: expected_version,
      now: clock.call
    ), replayed: false)
  end

  def anonymize(authorization:, customer_id:, privacy_case_id:, expected_version:)
    authorize_customer!(authorization, :manage)
    now = clock.call
    data = nil
    ActiveRecord::Base.transaction do
      data = customer_repository.anonymize(
        organization_id: authorization.organization_id,
        branch_id: authorization.branch_id,
        actor_id: authorization.actor_id,
        customer_id: customer_id,
        privacy_case_id: privacy_case_id,
        expected_version: expected_version,
        now: now
      )
      loyalty_repository.freeze_for_anonymization(customer_id: customer_id, now: now)
    end
    Result.new(data: data, replayed: false)
  end

  def associate_order(authorization:, customer_id:, order_id:, expected_version:)
    authorize_customer!(authorization, :associate)
    customer = customer_repository.profile_for_operation(
      organization_id: authorization.organization_id, customer_id: customer_id
    )
    unless customer.fetch(:lifecycle_status) == "active"
      raise Customers::Domain::Errors::RuleViolation.new(
        "customer_inactive", "Only an active Customer may be associated with an Order"
      )
    end
    result = ActiveRecord::Base.transaction do
      associated = order_gateway.associate(
        authorization: authorization,
        order_id: order_id,
        customer_id: customer_id,
        expected_version: expected_version,
        now: clock.call
      )
      customer_repository.record_order_association(
        organization_id: authorization.organization_id,
        branch_id: authorization.branch_id,
        actor_id: authorization.actor_id,
        customer_id: customer_id,
        now: clock.call
      ) unless associated.fetch(:replayed)
      associated
    end
    Result.new(data: { customer_id: customer_id, order: result.fetch(:order) }, replayed: result.fetch(:replayed))
  end

  def loyalty(authorization:, customer_id:)
    authorize_loyalty!(authorization, :read)
    Result.new(data: loyalty_repository.snapshot(
      organization_id: authorization.organization_id, customer_id: customer_id
    ), replayed: false)
  end

  def redeem(authorization:, customer_id:, order_id:, points:, expected_version:, idempotency_key:)
    authorize_loyalty!(authorization, :redeem)
    customer = customer_repository.profile_for_operation(
      organization_id: authorization.organization_id, customer_id: customer_id
    )
    unless customer.fetch(:lifecycle_status) == "active"
      raise Loyalty::Domain::Errors::RuleViolation.new("loyalty_account_frozen", "Customer is not active")
    end
    now = clock.call
    data = replayed = nil
    ActiveRecord::Base.transaction do
      data = order_gateway.redeem(
        authorization: authorization,
        order_id: order_id,
        customer_id: customer_id,
        expected_version: expected_version,
        now: now
      ) do |order|
        redemption, was_replayed = loyalty_repository.redeem(
          organization_id: authorization.organization_id,
          branch_id: authorization.branch_id,
          actor_id: authorization.actor_id,
          customer_id: customer_id,
          order_id: order_id,
          points: points,
          order_total: order.gross_total_amount,
          idempotency_key: idempotency_key,
          now: now
        )
        replayed = was_replayed
        [ redemption, was_replayed ]
      end
    end
    Result.new(data: data, replayed: replayed)
  end

  def request_adjustment(authorization:, customer_id:, points_delta:, reason:, idempotency_key:)
    authorize_loyalty!(authorization, :adjust_request)
    data, replayed = loyalty_repository.request_adjustment(
      organization_id: authorization.organization_id,
      branch_id: authorization.branch_id,
      actor_id: authorization.actor_id,
      customer_id: customer_id,
      points_delta: points_delta,
      reason: reason,
      idempotency_key: idempotency_key,
      now: clock.call
    )
    Result.new(data: data, replayed: replayed)
  end

  def decide_adjustment(authorization:, request_id:, decision:, expected_version:, idempotency_key:)
    authorize_loyalty!(authorization, :adjust_approve)
    data, replayed = loyalty_repository.decide_adjustment(
      organization_id: authorization.organization_id,
      actor_id: authorization.actor_id,
      authority_kind: authorization.authority_kind,
      request_id: request_id,
      decision: decision,
      expected_version: expected_version,
      idempotency_key: idempotency_key,
      now: clock.call
    )
    Result.new(data: data, replayed: replayed)
  end

  private

  attr_reader :customer_repository, :loyalty_repository, :order_gateway, :history_reader, :clock

  def branch!(authorization)
    Organization::Infrastructure::Persistence::BranchRecord.find_by!(
      id: authorization.branch_id, organization_id: authorization.organization_id
    )
  rescue ActiveRecord::RecordNotFound
    raise Customers::Domain::Errors::RuleViolation.new("resource_not_found", "Branch was not found")
  end

  def authorize_customer!(authorization, operation)
    return if Customers::Application::Contracts::Authorization.trusted?(authorization, operation: operation)
    raise Customers::Domain::Errors::RuleViolation.new("forbidden", "Customer authorization is required")
  end

  def authorize_loyalty!(authorization, operation)
    return if Loyalty::Application::Contracts::Authorization.trusted?(authorization, operation: operation)
    raise Loyalty::Domain::Errors::RuleViolation.new("forbidden", "Loyalty authorization is required")
  end
end

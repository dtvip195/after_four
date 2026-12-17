class OrderingOrderReadScopeAdapter
  IdentityAuthorization = Identity::Application::Contracts::BusinessAuthorization
  OrderReadScope = Orders::Application::Contracts::OrderReadScope
  OrderVisibilityPolicy = Orders::Domain::Policies::OrderVisibilityPolicy
  BrandContracts = BrandManagement::Application::Contracts

  def initialize(directory_query: default_directory_query, visibility_policy: OrderVisibilityPolicy.new)
    @directory_query = directory_query
    @visibility_policy = visibility_policy
  end

  def call(identity_authorization:)
    unless IdentityAuthorization.trusted?(identity_authorization)
      raise forbidden("Identity authorization is not trusted")
    end

    mode = visibility_policy.scope_for(
      authority_kind: identity_authorization.authority_kind,
      granted_capabilities: identity_authorization.granted_capabilities
    )
    return issue_scope(mode:, authorization: identity_authorization) if mode == :all

    branch = exact_branch(identity_authorization)
    starts_at, ends_at = business_day_bounds(
      at: identity_authorization.evaluated_at,
      timezone_name: branch.timezone_name
    )
    issue_scope(mode:, authorization: identity_authorization, starts_at:, ends_at:)
  rescue BrandManagement::Application::Errors::UnexpectedFailure, TZInfo::InvalidTimezoneIdentifier
    raise branch_context_unavailable
  rescue ArgumentError, NoMethodError, TypeError
    raise forbidden("Identity authorization cannot issue an Order read scope")
  end

  private

  attr_reader :directory_query, :visibility_policy

  def default_directory_query
    BrandManagement::Application::Queries::ReadOperationalContextDirectory.new(
      reader: BrandManagement::Infrastructure::Persistence::ActiveRecordOperationalContextDirectoryReader.new
    )
  end

  def exact_branch(authorization)
    result = directory_query.call(
      brand_reference: BrandContracts::BrandReference.new(authorization.brand_id)
    )
    raise branch_context_unavailable unless result.found?

    branch = result.directory.brands.flat_map(&:branches).find do |candidate|
      candidate.id == authorization.branch_id
    end
    raise branch_context_unavailable unless branch

    branch
  end

  def business_day_bounds(at:, timezone_name:)
    zone = ActiveSupport::TimeZone[timezone_name]
    raise branch_context_unavailable unless zone

    local_date = at.in_time_zone(zone).to_date
    [ local_date.in_time_zone(zone).utc, (local_date + 1.day).in_time_zone(zone).utc ]
  end

  def issue_scope(mode:, authorization:, starts_at: nil, ends_at: nil)
    OrderReadScope.__send__(
      :issue,
      mode:,
      branch_id: authorization.branch_id,
      starts_at:,
      ends_at:
    )
  end

  def forbidden(message)
    Orders::Domain::Errors::RuleViolation.new("forbidden", message)
  end

  def branch_context_unavailable
    Orders::Domain::Errors::RuleViolation.new(
      "branch_context_unavailable",
      "Branch context is unavailable"
    )
  end
end

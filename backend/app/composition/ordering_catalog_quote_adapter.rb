require "digest"
require "json"

class OrderingCatalogQuoteAdapter
  OrdersPort = Orders::Application::Ports::CommercialQuoteGateway

  def initialize(scope_resolver: nil, quote_query: nil)
    @scope_resolver = scope_resolver || method(:resolve_scope)
    @quote_query = quote_query || Catalog::Application::Queries::QuoteVariantCommercialTerms.new(
      reader: Catalog::Infrastructure::Persistence::ActiveRecordCommercialTermsReader.new
    )
  end

  def quote(authorization:, variant_id:, selections:, at:)
    unless Orders::Application::Contracts::CommandAuthorization.trusted?(authorization)
      return OrdersPort::Result.invalid
    end

    scope = scope_resolver.call(authorization)
    evaluated_at = at.to_time.utc
    result = quote_query.call(
      scope: scope,
      variant_reference: Catalog::Application::Contracts::VariantReference.new(variant_id),
      selections: selections,
      at: evaluated_at
    )
    return OrdersPort::Result.not_found if result.not_found?
    return OrdersPort::Result.invalid if result.invalid?
    return OrdersPort::Result.inconsistent if result.inconsistent?
    return OrdersPort::Result.unavailable(result.failure_reference.to_s) if result.unavailable?

    map_quote(result.quote, selections)
  rescue ArgumentError, Catalog::Application::Errors::UnexpectedFailure,
    Organization::Application::Errors::UnexpectedFailure
    OrdersPort::Result.inconsistent
  end

  private

  attr_reader :scope_resolver, :quote_query

  def resolve_scope(authorization)
    result = Organization::Application::Queries::ResolveBranchAncestry.new(
      reader: Organization::Infrastructure::Persistence::ActiveRecordBranchAncestryReader.new
    ).call(Organization::Application::Contracts::BranchReference.new(authorization.branch_id))
    unless result.resolved? && result.ancestry.organization_id.value == authorization.organization_id
      raise ArgumentError, "Order authorization Branch ancestry is invalid"
    end

    Catalog::Application::Contracts::CatalogScope.new(
      organization_id: authorization.organization_id,
      brand_id: result.ancestry.brand_id.value,
      branch_id: authorization.branch_id
    )
  end

  def map_quote(quote, selections)
    price = quote.price
    modifier_snapshot = modifier_snapshot(quote.modifier_groups, selections)
    semantic_evidence = {
      branch_id: quote.branch_id,
      category_id: quote.category_id,
      category_name: quote.category_name,
      product_id: quote.product_id,
      product_name: quote.product_name,
      variant_id: quote.variant_id,
      variant_name: quote.variant_name,
      modifier_snapshot: modifier_snapshot,
      price_version_id: price&.price_version_id,
      publication_decision_reference: price&.publication_decision_reference,
      unit_price_amount: price&.amount,
      currency_code: price&.currency_code,
      menu_revision: quote.menu_revision
    }
    OrdersPort::Result.found(
      OrdersPort::Quote.new(
        **semantic_evidence,
        accepted: quote.accepted?,
        evaluated_at: quote.evaluated_at.to_time.utc,
        evidence_fingerprint: Digest::SHA256.hexdigest(JSON.generate(semantic_evidence))
      )
    )
  end

  def modifier_snapshot(groups, selections)
    groups.sort_by { |group| [ group.position, group.id ] }.flat_map do |group|
      selected_ids = selections.fetch(group.id, [])
      group.options.select { |option| selected_ids.include?(option.id) }
        .sort_by { |option| [ option.position, option.id ] }
        .map do |option|
          {
            "group_id" => group.id,
            "group_name" => group.name,
            "option_id" => option.id,
            "option_name" => option.name
          }.freeze
        end
    end.freeze
  end
end

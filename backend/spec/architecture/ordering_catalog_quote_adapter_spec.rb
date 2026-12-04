require "rails_helper"

RSpec.describe OrderingCatalogQuoteAdapter do
  it "maps an accepted Catalog Quote into Orders-owned evidence without HTTP or Catalog persistence access" do
    now = Time.utc(2026, 12, 4, 10, 0, 0)
    branch_id = SecureRandom.uuid
    option_id = SecureRandom.uuid
    group_id = SecureRandom.uuid
    price = Catalog::Application::Contracts::EffectiveVariantPrice.new(
      variant_id: SecureRandom.uuid,
      branch_id: branch_id,
      price_version_id: SecureRandom.uuid,
      amount: 45_000,
      currency_code: "VND",
      effective_from: now - 60,
      resolved_at: now,
      publication_decision_reference: SecureRandom.uuid
    )
    group = Catalog::Application::Contracts::CommercialModifierGroup.new(
      id: group_id,
      code: "MILK",
      name: "Milk",
      minimum_selections: 0,
      maximum_selections: 1,
      position: 1,
      options: [ Catalog::Application::Contracts::CommercialModifierOption.new(
        id: option_id,
        code: "OAT",
        name: "Oat",
        position: 1
      ) ]
    )
    quote = Catalog::Application::Contracts::CommercialQuote.new(
      variant_id: price.variant_id,
      branch_id: branch_id,
      category_id: SecureRandom.uuid,
      category_name: "Coffee",
      product_id: SecureRandom.uuid,
      product_name: "Latte",
      variant_name: "Regular",
      sellable: true,
      accepted: true,
      rejection_reasons: [],
      price: price,
      modifier_groups: [ group ],
      selections_valid: true,
      selection_reasons: [],
      menu_revision: 4,
      evaluated_at: now
    )
    query = Struct.new(:result) do
      def call(**) = result
    end.new(Catalog::Application::Contracts::CommercialQuoteResult.found(quote))
    scope = Catalog::Application::Contracts::CatalogScope.new(
      organization_id: SecureRandom.uuid,
      brand_id: SecureRandom.uuid,
      branch_id: branch_id
    )
    authorization = Orders::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: :item_add,
      actor_id: SecureRandom.uuid,
      organization_id: scope.organization_id,
      branch_id: branch_id,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      capability: "pos.orders.update",
      authority_kind: :owner,
      role_assignment_reference: SecureRandom.uuid,
      employee_reference: nil,
      assurance_reference: SecureRandom.uuid,
      authorized_at: now
    )

    result = described_class.new(
      scope_resolver: ->(_authorization) { scope },
      quote_query: query
    ).quote(
      authorization: authorization,
      variant_id: price.variant_id,
      selections: { group_id => [ option_id ] },
      at: now
    )

    expect(result).to be_found
    expect(result.quote).to have_attributes(
      publication_decision_reference: price.publication_decision_reference,
      unit_price_amount: 45_000,
      currency_code: "VND",
      accepted: true
    )
    expect(result.quote.modifier_snapshot).to eq([ {
      "group_id" => group_id,
      "group_name" => "Milk",
      "option_id" => option_id,
      "option_name" => "Oat"
    } ])
  end
end

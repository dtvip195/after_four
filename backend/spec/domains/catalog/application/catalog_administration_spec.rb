require "rails_helper"

RSpec.describe "Catalog administration Application" do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:scope) do
    Catalog::Application::Contracts::CatalogScope.new(
      organization_id: organization.id,
      brand_id: brand.id,
      branch_id: branch.id
    )
  end
  let(:repository) { Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration.new }
  let(:actor) { create(:identity_user_record, organization_id: organization.id) }
  let(:now) { Time.utc(2026, 12, 3, 5) }

  def authorization(operation)
    Catalog::Application::Contracts::AdministrationAuthorization.__send__(
      :issue,
      operation:,
      organization_id: organization.id,
      actor_id: actor.id,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      assurance_reference: SecureRandom.uuid,
      role_assignment_reference: SecureRandom.uuid,
      authorized_at: now
    )
  end

  def authorization_resolver(operation)
    resolved = authorization(operation)
    Class.new do
      define_method(:initialize) { |value| @value = value }
      define_method(:resolve) { |operation:| @value }
    end.new(resolved)
  end

  def no_op_mutation_gate
    ->(**) { }
  end

  it "creates canonical Draft master data and enforces optimistic versions" do
    use_case = Catalog::Application::UseCases::ManageMasterData.new(repository:)
    category_change = use_case.create_category(
      authorization: authorization(:category_create),
      scope:,
      attributes: { code: " coffee ", name: "Coffee", position: 1 }
    )
    product_change = use_case.create_product(
      authorization: authorization(:product_create),
      scope:,
      attributes: {
        category_id: category_change.target_id,
        code: "salt-coffee",
        name: "Cà phê muối"
      }
    )
    variant_change = use_case.create_variant(
      authorization: authorization(:variant_create),
      scope:,
      attributes: {
        product_id: product_change.target_id,
        code: "salt-coffee-one-size",
        name: "Một cỡ",
        customer_visible: false
      }
    )

    expect(category_change.record).to include(code: "COFFEE", lifecycle_status: "draft")
    expect(product_change.record).to include(code: "SALT-COFFEE", lifecycle_status: "draft")
    expect(variant_change.record).to include(
      code: "SALT-COFFEE-ONE-SIZE",
      lifecycle_status: "draft",
      is_default: false
    )

    expect do
      use_case.update_category(
        authorization: authorization(:category_update),
        scope:,
        id: category_change.target_id,
        attributes: { name: "Coffee updated" },
        expected_version: 99
      )
    end.to raise_error(Catalog::Application::Errors::StaleRecord)
  end

  it "requires reasons for consequential lifecycle actions" do
    use_case = Catalog::Application::UseCases::ManageMasterData.new(repository:)
    category = use_case.create_category(
      authorization: authorization(:category_create),
      scope:,
      attributes: { code: "TEA", name: "Tea" }
    )

    expect do
      use_case.transition_category(
        authorization: authorization(:category_transition),
        scope:,
        id: category.target_id,
        action: :archive,
        reason: " ",
        expected_version: 0
      )
    end.to raise_error(Catalog::Application::Errors::ValidationFailed)
  end

  it "creates idempotent draft Prices but fails closed at publication authority" do
    category = create(:category_record, brand_record: brand)
    product = create(:product_record, category: category)
    variant = create(:product_variant_record, product: product)
    creation_request_id = SecureRandom.uuid
    use_case = Catalog::Application::UseCases::ManagePrices.new(
      repository:,
      publication_policy: Catalog::Infrastructure::Adapters::UnresolvedPricePublicationPolicy.new,
      clock: -> { now }
    )
    attributes = {
      variant_id: variant.id,
      creation_request_id:,
      amount_minor: 33_000,
      effective_from: now + 1.day,
      effective_until: nil
    }

    first = use_case.create(
      authorization: authorization(:price_create), scope:, attributes:
    )
    replay = use_case.create(
      authorization: authorization(:price_create), scope:, attributes:
    )
    submitted = use_case.submit(
      authorization: authorization(:price_submit),
      scope:,
      id: first.target_id,
      expected_version: 0
    )

    expect(replay.target_id).to eq(first.target_id)
    expect(Catalog::Infrastructure::Persistence::PriceVersionRecord.count).to eq(1)
    expect do
      use_case.publish(
        authorization: authorization(:price_publish),
        scope:,
        id: submitted.target_id,
        expected_version: submitted.record.fetch(:lock_version)
      )
    end.to raise_error(Catalog::Application::Errors::PolicyDecisionRequired)
    expect(Catalog::Infrastructure::Persistence::PriceVersionRecord.find(first.target_id))
      .to have_attributes(lifecycle_status: "submitted", published_at: nil)
  end

  it "applies Domain publication lifecycle eligibility after exact publication authority" do
    decision_reference = SecureRandom.uuid
    publication_policy = Class.new do
      include Catalog::Application::Ports::PricePublicationPolicy

      define_method(:initialize) { |reference| @reference = reference }
      define_method(:evaluate) do |**|
        Catalog::Application::Ports::PricePublicationPolicy::Result.new(
          allowed: true,
          decision_reference: @reference,
          reason: "test-only exact authority"
        )
      end
    end.new(decision_reference)
    price_id = SecureRandom.uuid

    %w[draft published cancelled].each do |status|
      application_repository = instance_double(
        Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration,
        price_status: status
      )
      expect(application_repository).not_to receive(:publish_price)

      expect do
        Catalog::Application::UseCases::ManagePrices.new(
          repository: application_repository,
          publication_policy:,
          clock: -> { now }
        ).publish(
          authorization: authorization(:price_publish),
          scope:,
          id: price_id,
          expected_version: 0
        )
      end.to raise_error(Catalog::Application::Errors::ValidationFailed)
    end

    submitted_repository = instance_double(
      Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration,
      price_status: "submitted"
    )
    expected_result = Object.new
    expect(submitted_repository).to receive(:publish_price).with(
      scope:,
      id: price_id,
      expected_version: 2,
      at: now,
      publication_decision_reference: decision_reference
    ).and_return(expected_result)

    result = Catalog::Application::UseCases::ManagePrices.new(
      repository: submitted_repository,
      publication_policy:,
      clock: -> { now }
    ).publish(
      authorization: authorization(:price_publish),
      scope:,
      id: price_id,
      expected_version: 2
    )

    expect(result).to equal(expected_result)
  end

  it "cancels unpublished Prices with a reason and blocks published cancellation authority" do
    category = create(:category_record, brand_record: brand)
    product = create(:product_record, category: category)
    variant = create(:product_variant_record, product: product)
    use_case = Catalog::Application::UseCases::ManagePrices.new(
      repository:,
      publication_policy: Catalog::Infrastructure::Adapters::UnresolvedPricePublicationPolicy.new,
      clock: -> { now }
    )
    draft = use_case.create(
      authorization: authorization(:price_create),
      scope:,
      attributes: {
        variant_id: variant.id,
        creation_request_id: SecureRandom.uuid,
        amount_minor: 33_000,
        effective_from: now + 1.day
      }
    )

    expect do
      use_case.cancel(
        authorization_resolver: authorization_resolver(:price_cancel),
        before_mutation: no_op_mutation_gate,
        scope:,
        id: draft.target_id,
        reason: " ",
        expected_version: 0
      )
    end.to raise_error(Catalog::Application::Errors::ValidationFailed)

    cancelled = use_case.cancel(
      authorization_resolver: authorization_resolver(:price_cancel),
      before_mutation: no_op_mutation_gate,
      scope:,
      id: draft.target_id,
      reason: "Input amount must be corrected",
      expected_version: 0
    )
    expect(cancelled.change).to have_attributes(reason: "Input amount must be corrected")
    expect(cancelled.change.record).to include(lifecycle_status: "cancelled", cancelled_at: now)

    published = create(
      :catalog_price_version_record,
      branch_record: branch,
      variant_record: variant,
      lifecycle_status: "published",
      effective_from: now - 1.hour,
      submitted_at: now - 3.hours,
      published_at: now - 2.hours,
      publication_decision_reference: SecureRandom.uuid
    )
    expect do
      use_case.cancel(
        authorization_resolver: authorization_resolver(:price_cancel),
        before_mutation: no_op_mutation_gate,
        scope:,
        id: published.id,
        reason: "Withdraw published price",
        expected_version: published.lock_version
      )
    end.to raise_error(Catalog::Application::Errors::UnauthorizedAdministration)

    expect do
      use_case.cancel(
        authorization_resolver: authorization_resolver(:price_cancel_published),
        before_mutation: no_op_mutation_gate,
        scope:,
        id: published.id,
        reason: "Withdraw published price",
        expected_version: published.lock_version
      )
    end.to raise_error(Catalog::Application::Errors::PolicyDecisionRequired)
    expect(published.reload.lifecycle_status).to eq("published")

    test_policy = Class.new do
      include Catalog::Application::Ports::PricePublicationPolicy

      def evaluate(**)
        Catalog::Application::Ports::PricePublicationPolicy::Result.new(
          allowed: true,
          decision_reference: SecureRandom.uuid,
          reason: "test-only"
        )
      end
    end.new
    authorized_use_case = Catalog::Application::UseCases::ManagePrices.new(
      repository:,
      publication_policy: test_policy,
      clock: -> { now }
    )
    expect do
      authorized_use_case.cancel(
        authorization_resolver: authorization_resolver(:price_cancel_published),
        before_mutation: no_op_mutation_gate,
        scope:,
        id: published.id,
        reason: "Test-only exact publication authority",
        expected_version: published.lock_version
      )
    end.to raise_error(Catalog::Application::Errors::ValidationFailed)
    expect(published.reload.lifecycle_status).to eq("published")
  end

  it "orchestrates Assortment-driven Branch Menu invalidation through Domain policy" do
    application_repository = instance_double(
      Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration
    )
    attributes = {
      variant_id: SecureRandom.uuid,
      included: true,
      available: true,
      position: 1
    }
    expect(application_repository).to receive(:upsert_assortment).with(
      scope:,
      attributes:,
      menu_transition: have_attributes(status: :draft, published_at: nil)
    ).and_return(:changed)

    result = Catalog::Application::UseCases::ManageBranchMenu.new(
      repository: application_repository
    ).upsert_assortment(
      authorization: authorization(:assortment_upsert),
      scope:,
      attributes:
    )

    expect(result).to eq(:changed)
  end

  it "bounds administration collections and reports truncation" do
    rows = 101.times.map do |index|
      {
        id: SecureRandom.uuid,
        brand_id: brand.id,
        code: format("CAT%03d", index),
        name: "Category #{index}",
        position: index,
        lifecycle_status: "draft",
        lock_version: 0,
        created_at: now,
        updated_at: now
      }
    end
    Catalog::Infrastructure::Persistence::CategoryRecord.insert_all!(rows)

    snapshot = repository.snapshot(scope:)

    expect(snapshot.fetch(:categories).length).to eq(100)
    expect(snapshot.dig(:collection_bounds, :limits, :categories)).to eq(100)
    expect(snapshot.dig(:collection_bounds, :truncated)).to include(:categories)
  end
end

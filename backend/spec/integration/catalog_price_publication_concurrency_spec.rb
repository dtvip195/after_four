require "rails_helper"

RSpec.describe "Catalog Price publication concurrency" do
  self.use_transactional_tests = false

  before do
    @organization = create(:organization_record)
    @brand = create(:brand_record, organization: @organization)
    @branch = create(:branch_record, brand: @brand)
    @actor = create(:identity_user_record, organization_id: @organization.id)
    @other_actor = create(:identity_user_record, organization_id: @organization.id)
    @category = create(:category_record, brand_record: @brand)
    @product = create(:product_record, category: @category)
    @variant = create(:product_variant_record, product: @product)
    @now = Time.now.utc.change(usec: 0)
  end

  after do
    cleanup_fixture
  end

  it "allows exactly one of two overlapping submitted Prices to publish" do
    prices = 2.times.map do
      create(
        :catalog_price_version_record,
        branch_record: @branch,
        variant_record: @variant,
        actor_record: @actor,
        lifecycle_status: "submitted",
        effective_from: @now + 1.day,
        submitted_at: @now
      )
    end
    ready = Queue.new
    release = Queue.new
    results = Queue.new

    policy = Class.new do
      include Catalog::Application::Ports::PricePublicationPolicy

      def evaluate(**)
        Catalog::Application::Ports::PricePublicationPolicy::Result.new(
          allowed: true,
          decision_reference: SecureRandom.uuid,
          reason: "test-only concurrent publication proof"
        )
      end
    end.new
    use_case = Catalog::Application::UseCases::ManagePrices.new(
      repository: Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration.new,
      publication_policy: policy,
      clock: -> { @now }
    )
    scope = Catalog::Application::Contracts::CatalogScope.new(
      organization_id: @organization.id,
      brand_id: @brand.id,
      branch_id: @branch.id
    )
    authorizations = prices.map do
      Catalog::Application::Contracts::AdministrationAuthorization.__send__(
        :issue,
        operation: :price_publish,
        organization_id: @organization.id,
        actor_id: SecureRandom.uuid,
        session_id: SecureRandom.uuid,
        correlation_id: SecureRandom.uuid,
        assurance_reference: SecureRandom.uuid,
        role_assignment_reference: SecureRandom.uuid,
        authorized_at: @now
      )
    end

    threads = prices.zip(authorizations).map do |price, authorization|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          release.pop
          begin
            use_case.publish(
              authorization:,
              scope:,
              id: price.id,
              expected_version: price.lock_version
            )
            results << :published
          rescue Catalog::Application::Errors::Conflict => error
            results << error
          end
        end
      end
    end
    2.times { ready.pop }
    2.times { release << true }
    threads.each(&:join)
    outcomes = 2.times.map { results.pop }

    expect(outcomes.count(:published)).to eq(1)
    expect(outcomes.count { |outcome| outcome.is_a?(Catalog::Application::Errors::Conflict) }).to eq(1)
    expect(
      Catalog::Infrastructure::Persistence::PriceVersionRecord.where(
        id: prices.map(&:id), lifecycle_status: "published"
      ).count
    ).to eq(1)
  end

  it "returns one immutable creation result for concurrent duplicate requests" do
    scope = Catalog::Application::Contracts::CatalogScope.new(
      organization_id: @organization.id,
      brand_id: @brand.id,
      branch_id: @branch.id
    )
    repository = Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration.new
    request_id = "concurrent-price-create-#{SecureRandom.hex(8)}"
    attributes = {
      variant_id: @variant.id,
      creation_request_id: request_id,
      amount_minor: 9_007_199_254_740_993,
      effective_from: @now + 1.day,
      effective_until: nil
    }
    ready = Queue.new
    release = Queue.new

    threads = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          release.pop
          repository.create_price(scope:, actor_id: @actor.id, attributes:)
        end
      end
    end
    2.times { ready.pop }
    2.times { release << true }
    changes = threads.map(&:value)

    expect(changes.map(&:target_id).uniq.length).to eq(1)
    expect(changes.map { |change| change.record.fetch(:amount_minor) }.uniq)
      .to eq([ "9007199254740993" ])
    expect(
      Catalog::Infrastructure::Persistence::PriceVersionRecord.where(
        organization_id: @organization.id,
        creation_request_id: request_id
      ).count
    ).to eq(1)
  end

  it "scopes Price idempotency and conflict decisions to the initiating actor" do
    scope = Catalog::Application::Contracts::CatalogScope.new(
      organization_id: @organization.id,
      brand_id: @brand.id,
      branch_id: @branch.id
    )
    repository = Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration.new
    request_id = "actor-bound-price-create-#{SecureRandom.hex(8)}"
    attributes = {
      variant_id: @variant.id,
      creation_request_id: request_id,
      amount_minor: 33_000,
      effective_from: @now + 1.day,
      effective_until: nil
    }

    owner_a = repository.create_price(scope:, actor_id: @actor.id, attributes:)
    owner_a_replay = repository.create_price(scope:, actor_id: @actor.id, attributes:)
    expect(owner_a_replay.target_id).to eq(owner_a.target_id)
    expect do
      repository.create_price(
        scope:,
        actor_id: @actor.id,
        attributes: attributes.merge(amount_minor: 34_000)
      )
    end.to raise_error(Catalog::Application::Errors::Conflict)

    owner_b = repository.create_price(scope:, actor_id: @other_actor.id, attributes:)
    expect(owner_b.target_id).not_to eq(owner_a.target_id)
    expect(owner_b.record.fetch(:created_by_actor_id)).to eq(@other_actor.id)
  end

  it "does not coalesce concurrent cross-actor Price requests" do
    scope = Catalog::Application::Contracts::CatalogScope.new(
      organization_id: @organization.id,
      brand_id: @brand.id,
      branch_id: @branch.id
    )
    request_id = "cross-actor-price-create-#{SecureRandom.hex(8)}"
    attributes = {
      variant_id: @variant.id,
      creation_request_id: request_id,
      amount_minor: 35_000,
      effective_from: @now + 1.day,
      effective_until: nil
    }
    ready = Queue.new
    release = Queue.new
    actor_ids = [ @actor.id, @other_actor.id ]
    threads = actor_ids.map do |actor_id|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          repository = Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration.new
          ready << true
          release.pop
          repository.create_price(scope:, actor_id:, attributes:)
        end
      end
    end
    2.times { ready.pop }
    2.times { release << true }
    changes = threads.map(&:value)

    expect(changes.map(&:target_id).uniq.length).to eq(2)
    expect(changes.map { |change| change.record.fetch(:created_by_actor_id) }).to match_array(actor_ids)
  end

  it "returns one immutable audited result through the production transaction composition" do
    scope = Catalog::Application::Contracts::CatalogScope.new(
      organization_id: @organization.id,
      brand_id: @brand.id,
      branch_id: @branch.id
    )
    request_id = "composed-concurrent-price-create-#{SecureRandom.hex(8)}"
    arguments = {
      attributes: {
        variant_id: @variant.id,
        creation_request_id: request_id,
        amount_minor: 9_007_199_254_740_993,
        effective_from: @now + 1.day,
        effective_until: nil
      }
    }
    ready = Queue.new
    release = Queue.new

    threads = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          release.pop
          CatalogCommercialComposition.execute(
            identity_authorization: organization_authorization(:price_create),
            operation: :price_create,
            scope:,
            arguments:
          )
        end
      end
    end
    2.times { ready.pop }
    2.times { release << true }
    results = threads.map(&:value)

    expect(results.map { |result| result.change.target_id }.uniq.length).to eq(1)
    expect(results.map { |result| result.audit_receipt.event_id }.uniq.length).to eq(1)
    expect(
      Catalog::Infrastructure::Persistence::PriceVersionRecord.where(
        organization_id: @organization.id,
        creation_request_id: request_id
      ).count
    ).to eq(1)
  end

  private

  def cleanup_fixture
    connection = ActiveRecord::Base.connection
    protected_triggers.each do |table, trigger|
      connection.execute("ALTER TABLE #{table} DISABLE TRIGGER #{trigger}")
    end
    Catalog::Infrastructure::Persistence::PriceVersionRecord
      .where(branch_id: @branch.id).delete_all
    Catalog::Infrastructure::Persistence::ProductVariantRecord
      .where(brand_id: @brand.id).delete_all
    Catalog::Infrastructure::Persistence::ProductRecord
      .where(brand_id: @brand.id).delete_all
    Catalog::Infrastructure::Persistence::CategoryRecord
      .where(brand_id: @brand.id).delete_all
    Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord
      .where(organization_id: @organization.id).delete_all
    @branch.delete
    @other_actor.delete
    @actor.delete
    connection.execute("ALTER TABLE public.organizations DISABLE TRIGGER ALL")
    ActiveRecord::Base.transaction do
      @organization.delete
      @brand.delete
    end
  ensure
    connection&.execute("ALTER TABLE public.organizations ENABLE TRIGGER ALL")
    protected_triggers.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE #{table} ENABLE TRIGGER #{trigger}")
    end
  end

  def protected_triggers
    [
      %w[catalog_price_versions catalog_price_versions_purge_forbidden],
      %w[product_variants product_variants_purge_forbidden],
      %w[products products_purge_forbidden],
      %w[categories categories_purge_forbidden],
      %w[organization_audit_events organization_audit_events_reject_update_delete]
    ]
  end

  def organization_authorization(_operation)
    Identity::Application::Contracts::OrganizationAuthorization.__send__(
      :issue,
      user_id: @actor.id,
      session_id: SecureRandom.uuid,
      organization_id: @organization.id,
      capability: Identity::Domain::ValueObjects::OrganizationCapability::CATALOG_PRICE_MANAGE,
      role_assignment_id: SecureRandom.uuid,
      evaluated_at: @now,
      assurance_reference: Identity::Application::Contracts::SafeFailureReference.new(SecureRandom.uuid),
      correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(SecureRandom.uuid)
    )
  end
end

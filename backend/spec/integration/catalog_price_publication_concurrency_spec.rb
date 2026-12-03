require "rails_helper"

RSpec.describe "Catalog Price publication concurrency" do
  self.use_transactional_tests = false

  before do
    @organization = create(:organization_record)
    @brand = create(:brand_record, organization: @organization)
    @branch = create(:branch_record, brand: @brand)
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
        lifecycle_status: "submitted",
        effective_from: @now + 1.day,
        submitted_at: @now
      )
    end
    ready = Queue.new
    release = Queue.new
    results = Queue.new

    threads = prices.map do |price|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          record = Catalog::Infrastructure::Persistence::PriceVersionRecord.find(price.id)
          ready << true
          release.pop
          begin
            record.update!(
              lifecycle_status: "published",
              published_at: @now,
              publication_decision_reference: SecureRandom.uuid
            )
            results << :published
          rescue ActiveRecord::StatementInvalid => error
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
    failure = outcomes.find { |outcome| outcome.is_a?(ActiveRecord::StatementInvalid) }
    expect(failure&.message).to include("catalog_price_versions_no_published_overlap")
    expect(
      Catalog::Infrastructure::Persistence::PriceVersionRecord.where(
        id: prices.map(&:id), lifecycle_status: "published"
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
    @branch.delete
    @brand.delete
    @organization.delete
  ensure
    protected_triggers.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE #{table} ENABLE TRIGGER #{trigger}")
    end
  end

  def protected_triggers
    [
      %w[catalog_price_versions catalog_price_versions_purge_forbidden],
      %w[product_variants product_variants_purge_forbidden],
      %w[products products_purge_forbidden],
      %w[categories categories_purge_forbidden]
    ]
  end
end

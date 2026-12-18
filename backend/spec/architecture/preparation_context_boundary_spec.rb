require "rails_helper"

RSpec.describe "Preparation context boundary" do
  let(:infrastructure_files) do
    Dir[Rails.root.join("app/contexts/preparation/infrastructure/**/*.rb")].sort
  end

  it "does not query or join tables owned by Orders from Preparation Infrastructure" do
    forbidden_sql = /(?:\bJOIN|\bFROM|\bUPDATE|\bINTO)\s+(?:public\.)?orders\b/i

    infrastructure_files.each do |path|
      source = File.read(path)
      expect(source).not_to match(forbidden_sql), path
      expect(source).not_to match(/\bOrders::Infrastructure\b/), path
      expect(source).not_to include("orders_preparation_visibility_sources"), path
      expect(source).not_to include("orders_preparation_visibility_backfill_runs"), path
    end
  end

  it "uses the immutable Preparation-owned visibility fact for scoped reads" do
    read_model = File.read(
      Rails.root.join(
        "app/contexts/preparation/infrastructure/persistence/active_record_preparation_ticket_read_model.rb"
      )
    )
    handoffs = File.read(
      Rails.root.join(
        "app/contexts/preparation/infrastructure/persistence/active_record_handoff_repository.rb"
      )
    )

    expect(read_model).to include("preparation_tickets.order_created_at >= ?")
    expect(handoffs).to include("preparation_tickets.order_created_at >= ?")
  end
end

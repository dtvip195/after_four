require "rails_helper"

RSpec.describe "Order confirmation commercial snapshot isolation", :concurrency do
  self.use_transactional_tests = false

  it "opens the outer confirmation transaction at repeatable-read isolation" do
    unit_of_work = Orders::Infrastructure::Persistence::ActiveRecordUnitOfWork.new(
      isolation: :repeatable_read
    )

    observed = unit_of_work.call do
      ApplicationRecord.connection.select_value("SHOW transaction_isolation")
    end

    expect(observed).to eq("repeatable read")
  end
end

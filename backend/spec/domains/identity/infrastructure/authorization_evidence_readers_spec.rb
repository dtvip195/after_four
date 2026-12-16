require "rails_helper"

RSpec.describe "Identity authorization evidence persistence" do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, brand_id: brand.id) }
  let(:user) { create(:identity_user_record, brand_id: brand.id) }
  let(:employee) do
    Workforce::Infrastructure::Persistence::EmployeeRecord.create!(brand_id: brand.id)
  end
  let(:evaluated_at) { Time.utc(2026, 12, 1, 2, 0, 0) }

  it "resolves one effective User–Employee Link and treats termination as a historical end" do
    record = Identity::Infrastructure::Persistence::UserEmployeeLinkRecord.create!(
      user_id: user.id,
      employee_id: employee.id,
      brand_id: brand.id,
      effective_from: evaluated_at - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
    reader = Identity::Infrastructure::Adapters::ActiveRecordUserEmployeeLinkReader.new

    expect(reader.call(
      user_id: user.id,
      brand_id: brand.id,
      evaluated_at: evaluated_at
    )).to be_found

    record.update!(
      terminated_at: evaluated_at + 1.minute,
      termination_approval_reference: SecureRandom.uuid,
      terminated_by_user_id: approver.id
    )

    expect(reader.call(
      user_id: user.id,
      brand_id: brand.id,
      evaluated_at: evaluated_at + 2.minutes
    )).to be_absent
    expect { record.destroy! }.to raise_error(ActiveRecord::StatementInvalid, /history cannot be deleted/)
  end
end

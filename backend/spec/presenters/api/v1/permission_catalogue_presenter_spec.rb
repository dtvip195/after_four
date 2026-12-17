require "rails_helper"

RSpec.describe Api::V1::PermissionCataloguePresenter do
  subject(:payload) do
    described_class.render(
      capabilities: AccessControl::Domain::PermissionCatalogue.grouped,
      report_categories: AccessControl::Domain::PermissionCatalogue::REPORT_CATEGORIES,
      period_scopes: AccessControl::Domain::PermissionCatalogue::PERIOD_SCOPES,
      branch_scopes: AccessControl::Domain::PermissionCatalogue::BRANCH_SCOPES
    )
  end

  it "preserves every stable capability identifier while presenting Vietnamese metadata" do
    entries = payload.fetch(:capabilities).values.flatten

    expect(entries.map { |entry| entry.fetch(:identifier) })
      .to contain_exactly(*AccessControl::Domain::PermissionCatalogue.identifiers)
    expect(entries).to all(include(:identifier, :domain, :label, :description))
    expect(entries.map { |entry| entry.fetch(:label) }).to include("Xem đơn hàng")
    expect(entries.map { |entry| entry.fetch(:description) })
      .to all(end_with("trong phạm vi thành viên chi nhánh đã chọn."))
  end

  it "preserves stable report dimension identifiers" do
    expect(payload.fetch(:report_categories)).to eq(AccessControl::Domain::PermissionCatalogue::REPORT_CATEGORIES)
    expect(payload.fetch(:period_scopes)).to eq(AccessControl::Domain::PermissionCatalogue::PERIOD_SCOPES)
    expect(payload.fetch(:branch_scopes)).to eq(AccessControl::Domain::PermissionCatalogue::BRANCH_SCOPES)
  end

  it "preserves the machine-readable capability grouping keys" do
    expect(payload.fetch(:capabilities).keys)
      .to eq(AccessControl::Domain::PermissionCatalogue.grouped.keys)
  end
end

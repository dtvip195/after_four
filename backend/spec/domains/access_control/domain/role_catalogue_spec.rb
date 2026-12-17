require "spec_helper"
require_relative "../../../../app/contexts/identity/domain/value_objects/pos_capability"
require_relative "../../../../app/contexts/identity/domain/value_objects/brand_capability"
require_relative "../../../../app/contexts/access_control/domain/permission_catalogue"
require_relative "../../../../app/contexts/access_control/domain/role_catalogue"

RSpec.describe AccessControl::Domain::RoleCatalogue do
  it "defines exactly the two provisioned Brand roles with Vietnamese metadata" do
    expect(described_class.default_roles.map(&:key)).to eq(%w[staff manager])
    expect(described_class.fetch("staff")).to have_attributes(
      name: "Nhân viên",
      description: "Bán hàng và xử lý đơn tại các chi nhánh được phân công.",
      parent_key: nil
    )
    expect(described_class.fetch("manager")).to have_attributes(
      name: "Quản lý",
      description: "Quản lý vận hành, thực đơn và mọi quyền của Nhân viên.",
      parent_key: "staff"
    )
  end

  it "makes Manager an explicit strict superset of Staff without duplicating inherited grants" do
    staff = described_class.effective_capabilities("staff")
    manager = described_class.effective_capabilities("manager")

    expect(manager).to include(*staff)
    expect(manager.length).to be > staff.length
    expect(described_class.fetch("manager").direct_capabilities & staff).to be_empty
    expect(manager).to include(
      "catalog.category.manage",
      "catalog.product.manage",
      "catalog.variant.manage",
      "catalog.modifier.manage",
      "catalog.branch_menu.publish",
      "pos.orders.history.read"
    )
    expect(manager).not_to include(
      "workforce.staff.manage",
      "audit.brand.export",
      "catalog.price.publish"
    )
  end

  it "keeps Staff to sales and frontline operations without management or platform authority" do
    staff = described_class.effective_capabilities("staff")

    expect(staff).to include("pos.orders.read", "pos.orders.create", "pos.orders.update")
    expect(staff).not_to include(
      "pos.orders.history.read",
      "catalog.category.manage",
      "workforce.staff.manage",
      "audit.brand.export",
      "platform.brand.create"
    )
  end

  it "derives Owner authority from every registered Brand operation rather than an ordinary role" do
    expect(described_class.default_roles.map(&:key)).not_to include("owner")
    expect(described_class.owner_capabilities)
      .to contain_exactly(*AccessControl::Domain::PermissionCatalogue.identifiers)
  end

  it "contains only registered runtime capabilities" do
    role_capabilities = described_class.default_roles.flat_map(&:direct_capabilities)

    expect(role_capabilities).to all(satisfy do |capability|
      AccessControl::Domain::PermissionCatalogue.capability?(capability)
    end)
  end
end

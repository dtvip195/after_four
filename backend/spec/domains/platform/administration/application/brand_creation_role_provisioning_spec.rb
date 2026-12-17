require "rails_helper"

RSpec.describe "Platform Brand creation default roles" do
  let(:root) do
    Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "root-brand-creation@example.test",
      display_name: "Root Brand creation",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      status: "active",
      activated_at: Time.current
    )
  end
  let(:context) { Struct.new(:root_identity_id, :session_id).new(root.id, SecureRandom.uuid) }
  let(:audit_trail) { instance_double(Platform::Administration::Application::Ports::AuditTrail) }
  let(:role_provisioner) { BrandRoleProvisioningAdapter.new }
  let(:workflow) do
    Platform::Administration::Application::Workflows::AdministrationWorkflow.new(
      notification_publisher: nil,
      notification_health: nil,
      directory: BrandPlatformDirectoryComposition.use_case,
      identity_gateway: nil,
      support_access: nil,
      audit_trail:,
      target_directory: PlatformTargetAdministrationDirectory.new,
      transaction_boundary: Platform::Administration::Infrastructure::ActiveRecordTransactionBoundary.new,
      runtime_configuration: nil,
      brand_role_provisioner: role_provisioner
    )
  end

  before { allow(audit_trail).to receive(:append) }

  it "publishes Manager and Staff before returning the Brand" do
    result = workflow.create_brand(
      context:,
      name: "Thương hiệu mới",
      slug: "thuong-hieu-#{SecureRandom.hex(4)}"
    )
    brand_id = result.fetch(:brand).fetch(:id)

    expect(AccessControl::Infrastructure::Persistence::PermissionProfileRecord.where(
      brand_id:
    ).pluck(:system_key)).to contain_exactly("staff", "manager")
    expect(AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.where(
      brand_id:, status: "published"
    ).count).to eq(2)
  end

  it "rolls the Brand back if default-role provisioning fails" do
    failing_provisioner = Object.new
    def failing_provisioner.call(**)
      raise ActiveRecord::RecordInvalid.new(
        AccessControl::Infrastructure::Persistence::PermissionProfileRecord.new
      )
    end
    allow(workflow).to receive(:brand_role_provisioner).and_return(failing_provisioner)
    slug = "rollback-brand-#{SecureRandom.hex(4)}"

    expect do
      workflow.call(operation: :create_brand, context:, input: { name: "Rollback Brand", slug: })
    end.to raise_error(Platform::Administration::Application::Errors::InvalidInput)
    expect(BrandManagement::Infrastructure::Persistence::BrandRecord.where(slug:)).not_to exist
  end
end

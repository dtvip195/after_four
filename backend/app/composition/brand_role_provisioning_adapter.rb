class BrandRoleProvisioningAdapter
  include Platform::Administration::Application::Ports::BrandRoleProvisioner

  def initialize(provisioner: AccessControlComposition.default_role_provisioner)
    @provisioner = provisioner
  end

  def call(brand_id:, created_by_platform_root_identity_id:)
    provisioner.call(brand_id:, created_by_platform_root_identity_id:)
  end

  private

  attr_reader :provisioner
end

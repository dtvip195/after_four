module OwnerAdministrationComposition
  module_function

  def use_case
    Identity::Application::UseCases::OwnerAdministration.new(
      repository: BrandOwnerAdministrationRepository.new(
        audit_log: PlatformAdministrationAuditLog.new,
        bank_beneficiary_administration: PaymentComposition.beneficiary_configuration_administration
      )
    )
  end
end

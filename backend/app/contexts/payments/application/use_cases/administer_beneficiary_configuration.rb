require "securerandom"

module Payments
  module Application
    module UseCases
      class AdministerBeneficiaryConfiguration
        include Ports::BeneficiaryConfigurationAdministration

        def initialize(repository:, protection:, unit_of_work:,
          policy: Domain::Policies::BankBeneficiaryConfigurationPolicy.new,
          clock: -> { Time.current }, id_generator: -> { SecureRandom.uuid })
          @repository = repository
          @protection = protection
          @unit_of_work = unit_of_work
          @policy = policy
          @clock = clock
          @id_generator = id_generator
        end

        def list(brand_id:)
          repository.list(brand_id:)
        end

        def configure(brand_id:, organization_id:, branch_id:, owner_membership_id:,
          bank_name:, account_holder:, account_number:, qr_payload: nil)
          unit_of_work.call do
            current = repository.latest_for_branch(branch_id:, lock: true)
            plan = policy.plan(
              configuration_id: id_generator.call,
              brand_id:,
              organization_id:,
              branch_id:,
              current_version: current&.version,
              current_configuration_id: current&.id,
              bank_name:,
              account_holder:,
              account_number:,
              qr_payload:
            )
            now = clock.call
            repository.revoke(
              configuration: current,
              owner_membership_id:,
              revoked_at: now
            ) if current&.status == "active"
            repository.create(
              plan:,
              protected_values: protection.protect(plan:),
              owner_membership_id:,
              effective_from: now
            )
          end
        rescue Domain::Errors::RuleViolation,
          Ports::BeneficiaryConfigurationProtection::InvalidConfiguration => error
          raise Ports::BeneficiaryConfigurationAdministration::InvalidConfiguration, error.message
        end

        def revoke(id:, brand_id:, owner_membership_id:)
          unit_of_work.call do
            configuration = repository.find_active(id:, brand_id:, lock: true)
            raise Ports::BeneficiaryConfigurationAdministration::NotFound unless configuration

            repository.revoke(
              configuration:,
              owner_membership_id:,
              revoked_at: clock.call
            )
          end
        end

        private

        attr_reader :repository, :protection, :unit_of_work, :policy, :clock, :id_generator
      end
    end
  end
end

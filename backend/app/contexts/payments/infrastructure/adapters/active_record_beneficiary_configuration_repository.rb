module Payments
  module Infrastructure
    module Adapters
      class ActiveRecordBeneficiaryConfigurationRepository
        include Application::Ports::BeneficiaryConfigurationRepository

        Record = Infrastructure::Persistence::BankTransferBeneficiaryConfigurationRecord
        Snapshot = Application::Ports::BeneficiaryConfigurationAdministration::Configuration

        def list(brand_id:)
          Record.where(brand_id:).order(:branch_id, version: :desc).map { |record| snapshot(record) }
        end

        def latest_for_branch(branch_id:, lock: false)
          scope = lock ? Record.lock : Record
          record = scope.where(branch_id:).order(version: :desc).first
          record && snapshot(record)
        end

        def find_active(id:, brand_id:, lock: false)
          scope = lock ? Record.lock : Record
          record = scope.find_by(id:, brand_id:, status: "active")
          record && snapshot(record)
        end

        def create(plan:, protected_values:, owner_membership_id:, effective_from:)
          record = Record.create!(
            id: plan.configuration_id,
            brand_id: plan.brand_id,
            organization_id: plan.organization_id,
            branch_id: plan.branch_id,
            version: plan.version,
            bank_name: plan.bank_name,
            account_holder: plan.account_holder,
            account_number_ciphertext: protected_values.account_number_ciphertext,
            account_number_digest: protected_values.account_number_digest,
            account_number_last4: protected_values.account_number_last4,
            qr_payload_ciphertext: protected_values.qr_payload_ciphertext,
            qr_payload_digest: protected_values.qr_payload_digest,
            configuration_digest: protected_values.configuration_digest,
            status: "active",
            effective_from:,
            supersedes_configuration_id: plan.supersedes_configuration_id,
            configured_by_owner_membership_id: owner_membership_id,
            created_at: effective_from,
            updated_at: effective_from
          )
          snapshot(record)
        end

        def revoke(configuration:, owner_membership_id:, revoked_at:)
          updated_at = [ revoked_at, configuration.updated_at + 0.000001 ].max
          updated = Record.where(id: configuration.id, status: "active").update_all(
            status: "revoked",
            revoked_at:,
            revoked_by_owner_membership_id: owner_membership_id,
            updated_at:
          )
          raise ActiveRecord::RecordNotSaved, "bank beneficiary revocation was not persisted" unless updated == 1

          snapshot(Record.find(configuration.id))
        end

        private

        def snapshot(record)
          Snapshot.new(
            id: record.id,
            brand_id: record.brand_id,
            organization_id: record.organization_id,
            branch_id: record.branch_id,
            version: record.version,
            bank_name: record.bank_name,
            account_holder: record.account_holder,
            masked_account_number: "••••#{record.account_number_last4}",
            qr_payload_digest: record.qr_payload_digest,
            configuration_digest: record.configuration_digest,
            status: record.status,
            effective_from: record.effective_from,
            revoked_at: record.revoked_at,
            supersedes_configuration_id: record.supersedes_configuration_id,
            configured_by_owner_membership_id: record.configured_by_owner_membership_id,
            revoked_by_owner_membership_id: record.revoked_by_owner_membership_id,
            created_at: record.created_at,
            updated_at: record.updated_at
          )
        end
      end
    end
  end
end

module Payments
  module Infrastructure
    module Persistence
      class BankTransferBeneficiaryConfigurationRecord < ApplicationRecord
        self.table_name = "bank_transfer_beneficiary_configurations"

        validates :brand_id, :organization_id, :branch_id, :version, :bank_name,
          :account_holder, :account_number_ciphertext, :account_number_digest,
          :account_number_last4, :configuration_digest, :status, :effective_from,
          :configured_by_owner_membership_id, presence: true
        validates :status, inclusion: { in: %w[active revoked] }
        validates :version, numericality: { only_integer: true, greater_than: 0 }
      end
    end
  end
end

module Payments
  module Application
    module Ports
      module BeneficiaryConfigurationAdministration
        class InvalidConfiguration < StandardError; end
        class NotFound < StandardError; end

        Configuration = Data.define(
          :id, :brand_id, :organization_id, :branch_id, :version, :bank_name,
          :account_holder, :masked_account_number, :qr_payload_digest,
          :configuration_digest, :status, :effective_from, :revoked_at,
          :supersedes_configuration_id, :configured_by_owner_membership_id,
          :revoked_by_owner_membership_id, :created_at, :updated_at
        )

        def list(**) = raise NotImplementedError
        def configure(**) = raise NotImplementedError
        def revoke(**) = raise NotImplementedError
      end
    end
  end
end

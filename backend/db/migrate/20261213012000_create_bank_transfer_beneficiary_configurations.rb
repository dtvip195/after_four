class CreateBankTransferBeneficiaryConfigurations < ActiveRecord::Migration[8.1]
  def up
    create_table :bank_transfer_beneficiary_configurations, id: :uuid do |t|
      t.uuid :brand_id, null: false
      t.uuid :organization_id, null: false
      t.uuid :branch_id, null: false
      t.integer :version, null: false
      t.string :bank_name, null: false, limit: 160
      t.string :account_holder, null: false, limit: 160
      t.text :account_number_ciphertext, null: false
      t.string :account_number_digest, null: false, limit: 64
      t.string :account_number_last4, null: false, limit: 4
      t.text :qr_payload_ciphertext
      t.string :qr_payload_digest, limit: 64
      t.string :configuration_digest, null: false, limit: 64
      t.string :status, null: false, limit: 24, default: "active"
      t.datetime :effective_from, null: false
      t.datetime :revoked_at
      t.uuid :supersedes_configuration_id
      t.uuid :configured_by_owner_membership_id, null: false
      t.uuid :revoked_by_owner_membership_id
      t.timestamps
    end

    add_foreign_key :bank_transfer_beneficiary_configurations, :brands, on_delete: :restrict
    add_foreign_key :bank_transfer_beneficiary_configurations, :organizations,
      column: [ :organization_id, :brand_id ],
      primary_key: [ :id, :brand_id ],
      name: "fk_bank_beneficiaries_organization_brand",
      on_delete: :restrict
    add_foreign_key :bank_transfer_beneficiary_configurations, :branches,
      column: [ :branch_id, :organization_id, :brand_id ],
      primary_key: [ :id, :organization_id, :brand_id ],
      name: "fk_bank_beneficiaries_branch_scope",
      on_delete: :restrict
    add_foreign_key :bank_transfer_beneficiary_configurations,
      :bank_transfer_beneficiary_configurations,
      column: :supersedes_configuration_id,
      name: "fk_bank_beneficiaries_supersedes",
      on_delete: :restrict
    add_foreign_key :bank_transfer_beneficiary_configurations, :brand_owner_memberships,
      column: :configured_by_owner_membership_id,
      name: "fk_bank_beneficiaries_configuring_owner",
      on_delete: :restrict
    add_foreign_key :bank_transfer_beneficiary_configurations, :brand_owner_memberships,
      column: :revoked_by_owner_membership_id,
      name: "fk_bank_beneficiaries_revoking_owner",
      on_delete: :restrict

    add_index :bank_transfer_beneficiary_configurations, [ :branch_id, :version ],
      unique: true, name: "uq_bank_beneficiaries_branch_version"
    add_index :bank_transfer_beneficiary_configurations, :branch_id,
      unique: true, where: "status = 'active'", name: "uq_bank_beneficiaries_active_branch"
    add_index :bank_transfer_beneficiary_configurations, :configuration_digest,
      unique: true, name: "uq_bank_beneficiaries_configuration_digest"
    add_check_constraint :bank_transfer_beneficiary_configurations,
      "version > 0", name: "bank_beneficiaries_version_positive"
    add_check_constraint :bank_transfer_beneficiary_configurations,
      "status IN ('active', 'revoked')", name: "bank_beneficiaries_status_allowed"
    add_check_constraint :bank_transfer_beneficiary_configurations,
      "account_number_digest ~ '^[0-9a-f]{64}$' AND " \
      "configuration_digest ~ '^[0-9a-f]{64}$' AND " \
      "(qr_payload_digest IS NULL OR qr_payload_digest ~ '^[0-9a-f]{64}$')",
      name: "bank_beneficiaries_digest_format"
    add_check_constraint :bank_transfer_beneficiary_configurations,
      "account_number_last4 ~ '^[[:alnum:]]{1,4}$'",
      name: "bank_beneficiaries_mask_suffix_format"
    add_check_constraint :bank_transfer_beneficiary_configurations,
      "(qr_payload_ciphertext IS NULL) = (qr_payload_digest IS NULL)",
      name: "bank_beneficiaries_qr_pair"
    add_check_constraint :bank_transfer_beneficiary_configurations,
      "(status = 'active' AND revoked_at IS NULL AND revoked_by_owner_membership_id IS NULL) OR " \
      "(status = 'revoked' AND revoked_at IS NOT NULL AND revoked_by_owner_membership_id IS NOT NULL)",
      name: "bank_beneficiaries_revocation_state"

    install_history_protection
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "bank beneficiary configuration and revocation history must be retained"
  end

  private

  def install_history_protection
    execute <<~SQL
      CREATE FUNCTION public.payments_protect_bank_beneficiary_history()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP IN ('DELETE', 'TRUNCATE') THEN
          RAISE EXCEPTION USING ERRCODE = 'PBC01',
            MESSAGE = 'bank beneficiary configuration history is immutable';
        END IF;
        IF ROW(NEW.id, NEW.brand_id, NEW.organization_id, NEW.branch_id, NEW.version,
               NEW.bank_name, NEW.account_holder, NEW.account_number_ciphertext,
               NEW.account_number_digest, NEW.account_number_last4,
               NEW.qr_payload_ciphertext, NEW.qr_payload_digest, NEW.configuration_digest,
               NEW.effective_from, NEW.supersedes_configuration_id,
               NEW.configured_by_owner_membership_id, NEW.created_at)
           IS DISTINCT FROM
           ROW(OLD.id, OLD.brand_id, OLD.organization_id, OLD.branch_id, OLD.version,
               OLD.bank_name, OLD.account_holder, OLD.account_number_ciphertext,
               OLD.account_number_digest, OLD.account_number_last4,
               OLD.qr_payload_ciphertext, OLD.qr_payload_digest, OLD.configuration_digest,
               OLD.effective_from, OLD.supersedes_configuration_id,
               OLD.configured_by_owner_membership_id, OLD.created_at) THEN
          RAISE EXCEPTION USING ERRCODE = 'PBC02',
            MESSAGE = 'invalid bank beneficiary configuration transition: immutable fields changed';
        END IF;
        IF OLD.status <> 'active' OR NEW.status <> 'revoked' THEN
          RAISE EXCEPTION USING ERRCODE = 'PBC02',
            MESSAGE = 'invalid bank beneficiary configuration transition: status';
        END IF;
        IF OLD.revoked_at IS NOT NULL OR NEW.revoked_at IS NULL THEN
          RAISE EXCEPTION USING ERRCODE = 'PBC02',
            MESSAGE = 'invalid bank beneficiary configuration transition: revocation time';
        END IF;
        IF OLD.revoked_by_owner_membership_id IS NOT NULL OR
           NEW.revoked_by_owner_membership_id IS NULL THEN
          RAISE EXCEPTION USING ERRCODE = 'PBC02',
            MESSAGE = 'invalid bank beneficiary configuration transition: revoking owner';
        END IF;
        IF NEW.updated_at < OLD.updated_at THEN
          RAISE EXCEPTION USING ERRCODE = 'PBC02',
            MESSAGE = 'invalid bank beneficiary configuration transition: timestamp regression';
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER bank_beneficiary_configurations_protect_history
      BEFORE UPDATE OR DELETE ON public.bank_transfer_beneficiary_configurations
      FOR EACH ROW EXECUTE FUNCTION public.payments_protect_bank_beneficiary_history();
      CREATE TRIGGER bank_beneficiary_configurations_reject_truncate
      BEFORE TRUNCATE ON public.bank_transfer_beneficiary_configurations
      FOR EACH STATEMENT EXECUTE FUNCTION public.payments_protect_bank_beneficiary_history();
      REVOKE ALL ON FUNCTION public.payments_protect_bank_beneficiary_history() FROM PUBLIC;
    SQL
  end
end

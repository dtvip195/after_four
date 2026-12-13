class BindOwnerStepUpToPrivilegedCommands < ActiveRecord::Migration[8.1]
  def up
    add_column :owner_webauthn_ceremonies, :command_intent_digest, :string, limit: 64
    add_column :owner_webauthn_ceremonies, :assurance_consumed_at, :datetime
    add_column :owner_webauthn_ceremonies, :assurance_consumption_reference, :uuid

    add_check_constraint :owner_webauthn_ceremonies,
      "command_intent_digest IS NULL OR command_intent_digest ~ '^[0-9a-f]{64}$'",
      name: "owner_ceremony_command_digest_format"
    add_check_constraint :owner_webauthn_ceremonies,
      "(assurance_consumed_at IS NULL) = (assurance_consumption_reference IS NULL)",
      name: "owner_ceremony_assurance_consumption_pair"
    add_check_constraint :owner_webauthn_ceremonies,
      "assurance_consumed_at IS NULL OR (purpose = 'step_up' AND outcome = 'succeeded')",
      name: "owner_ceremony_assurance_consumption_scope"
    add_index :owner_webauthn_ceremonies,
      [ :session_id, :action_code, :target_id, :command_intent_digest ],
      where: "purpose = 'step_up' AND outcome = 'succeeded' AND assurance_consumed_at IS NULL",
      name: "ix_owner_step_up_command_assurance"

    execute <<~SQL
      CREATE FUNCTION public.identity_protect_owner_step_up_assurance()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NEW.command_intent_digest IS DISTINCT FROM OLD.command_intent_digest THEN
          RAISE EXCEPTION USING
            ERRCODE = 'IOA01',
            MESSAGE = 'Owner command intent is immutable';
        END IF;

        IF OLD.assurance_consumed_at IS NOT NULL THEN
          IF NEW.assurance_consumed_at IS DISTINCT FROM OLD.assurance_consumed_at
             OR NEW.assurance_consumption_reference
                IS DISTINCT FROM OLD.assurance_consumption_reference THEN
            RAISE EXCEPTION USING
              ERRCODE = 'IOA02',
              MESSAGE = 'consumed Owner assurance is immutable';
          END IF;
        ELSIF NEW.assurance_consumed_at IS NOT NULL THEN
          IF OLD.purpose <> 'step_up' OR OLD.outcome <> 'succeeded'
             OR OLD.command_intent_digest IS NULL
             OR NEW.assurance_consumption_reference IS NULL
             OR NEW.assurance_consumed_at < OLD.consumed_at
             OR NEW.updated_at <= OLD.updated_at THEN
            RAISE EXCEPTION USING
              ERRCODE = 'IOA03',
              MESSAGE = 'invalid Owner assurance consumption transition';
          END IF;
        END IF;

        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER owner_webauthn_ceremonies_protect_step_up_assurance
      BEFORE UPDATE ON public.owner_webauthn_ceremonies
      FOR EACH ROW EXECUTE FUNCTION public.identity_protect_owner_step_up_assurance();

      REVOKE ALL ON FUNCTION public.identity_protect_owner_step_up_assurance() FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "consumed Owner command assurances are retained security evidence"
  end
end

class RecordPlatformRootOwnerAdmissionPolicy < ActiveRecord::Migration[8.1]
  def up
    replace_evidence_function(platform_root_policy: "platform-root-owner-admission-v1")
  end

  def down
    replace_evidence_function(platform_root_policy: "qualified-majority-v2")
  end

  private

  def replace_evidence_function(platform_root_policy:)
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.identity_record_owner_assignment_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, public
      AS $function$
      DECLARE
        evidence_invitation_id uuid;
      BEGIN
        IF NEW.assigned_by_type = 'platform_root' THEN
          SELECT invitations.id INTO evidence_invitation_id
          FROM public.owner_invitations AS invitations
          WHERE invitations.brand_id = NEW.brand_id
            AND invitations.owner_identity_id = NEW.owner_identity_id
            AND invitations.invited_by_type = 'platform_root'
            AND invitations.invited_by_id = NEW.assigned_by_id
            AND invitations.status = 'accepted'
          ORDER BY invitations.accepted_at DESC, invitations.id
          LIMIT 1;
        ELSIF NEW.assigned_by_type = 'owner_governance' THEN
          SELECT invitations.id INTO evidence_invitation_id
          FROM public.owner_invitations AS invitations
          WHERE invitations.owner_assignment_proposal_id = NEW.assigned_by_id
            AND invitations.brand_id = NEW.brand_id
            AND invitations.owner_identity_id = NEW.owner_identity_id
            AND invitations.status = 'accepted'
          ORDER BY invitations.accepted_at DESC, invitations.id
          LIMIT 1;
        END IF;

        INSERT INTO public.owner_assignment_history (
          id, brand_id, owner_identity_id, owner_invitation_id, status, generation,
          effective_from, governance_policy_version, transition_actor_type,
          transition_actor_id, lock_version, created_at, updated_at, suspended_at
        ) VALUES (
          NEW.id, NEW.brand_id, NEW.owner_identity_id, evidence_invitation_id,
          NEW.status, 1, NEW.assigned_at,
          CASE NEW.assigned_by_type
            WHEN 'platform_root' THEN #{connection.quote(platform_root_policy)}
            WHEN 'system_migration' THEN 'system-migration-v1'
            ELSE 'qualified-majority-v2'
          END,
          CASE NEW.assigned_by_type
            WHEN 'platform_root' THEN 'platform_root'
            WHEN 'owner_governance' THEN 'brand_owner'
            ELSE 'system'
          END,
          NEW.assigned_by_id, 0, NEW.created_at, NEW.updated_at, NEW.suspended_at
        ) ON CONFLICT (id) DO NOTHING;
        RETURN NEW;
      END
      $function$;
    SQL
  end
end

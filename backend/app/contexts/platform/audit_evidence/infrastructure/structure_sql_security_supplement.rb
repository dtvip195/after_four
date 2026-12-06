require_relative "workforce_employee_created_registration"
require_relative "catalog_commercial_registrations"
require_relative "catalog_integrity_registrations"
require_relative "pos_order_registrations"
require_relative "pos_payment_registrations"
require_relative "pos_payment_reconciliation_registrations"
require_relative "pos_payment_bank_settlement_registration"
require_relative "pos_payment_refund_registrations"
require_relative "preparation_ticket_registrations"

module Platform
  module AuditEvidence
    module Infrastructure
      module StructureSqlSecuritySupplement
        DUMP_COMPLETE = <<~SQL.chomp.freeze
          --
          -- PostgreSQL database dump complete
          --
        SQL

        REQUIRED_DUMP_FRAGMENTS = [
          "CREATE FUNCTION public.prevent_audit_event_mutation() RETURNS trigger",
          "CREATE TABLE public.organization_audit_event_catalog ("
        ].freeze
        ACTIVATION_MIGRATION_VERSION = "('20261201110000')".freeze
        PLATFORM_ADMINISTRATION_MIGRATION_VERSION = "('20261206150000')".freeze

        SUPPLEMENT_MARKER = "-- AFTER FOUR security supplement: immutable audit registration and ACL".freeze
        SUPPLEMENT = <<~SQL.chomp.freeze
          --
          #{SUPPLEMENT_MARKER}
          --

          REVOKE ALL ON FUNCTION public.prevent_audit_event_mutation() FROM PUBLIC;

          #{WorkforceEmployeeCreatedRegistration::CATALOG_INSERT_SQL}

          #{CatalogCommercialRegistrations.catalog_insert_sql}

          #{CatalogIntegrityRegistrations.catalog_insert_sql}

          #{PosOrderRegistrations.catalog_insert_sql}

          #{PosPaymentRegistrations.catalog_insert_sql}

          #{PosPaymentReconciliationRegistrations.catalog_insert_sql}

          #{PosPaymentBankSettlementRegistration::CATALOG_INSERT_SQL}

          #{PosPaymentRefundRegistrations.catalog_insert_sql}

          #{PreparationTicketRegistrations::CATALOG_INSERT_SQL}

          #{PreparationTicketRegistrations.human_catalog_insert_sql}
        SQL
        PLATFORM_GOVERNANCE_POLICY = <<~SQL.chomp.freeze
          INSERT INTO public.owner_governance_policies (
            id, version, status, addition_rule, removal_rule,
            root_countersign_removal, protect_final_active_owner,
            rules, effective_from, retired_at, created_at, updated_at
          )
          SELECT
            gen_random_uuid(), 'provisional-v1', 'retired',
            'unanimous_active_owners', 'unanimous_non_target_owners',
            TRUE, TRUE,
            '{"policy_version":"provisional-v1","addition_threshold":"unanimous_active_owners","removal_threshold":"unanimous_non_target_owners","root_countersign_removal":true,"protect_final_active_owner":true}'::jsonb,
            statement_timestamp(), statement_timestamp(), statement_timestamp(), statement_timestamp()
          WHERE NOT EXISTS (
            SELECT 1 FROM public.owner_governance_policies
            WHERE version = 'provisional-v1'
          );

          INSERT INTO public.owner_governance_policies (
            id, version, status, addition_rule, removal_rule,
            root_countersign_removal, protect_final_active_owner,
            rules, effective_from, created_at, updated_at
          )
          SELECT
            gen_random_uuid(), 'qualified-majority-v2', 'approved',
            'two_thirds_active_owners', 'two_thirds_non_target_owners',
            TRUE, TRUE,
            '{"policy_version":"qualified-majority-v2","equal_owner_authority":true,"non_response":"abstention","proposal_expiry_hours":168,"actions":{"add":{"threshold":"ceil(2n/3)","notice_hours":48},"depart":{"threshold":"signed_self_request","notice_hours":72},"suspend":{"threshold":"floor(n/2)+1","notice_hours":24},"emergency_suspend":{"initial_threshold":"one_non_target_owner_plus_root","review_threshold":"floor(n/2)+1","review_hours":72},"remove":{"threshold":"ceil(2n/3)","root_countersign":true,"notice_hours":72},"restore":{"threshold":"floor(n/2)+1","root_countersign_if_root_suspended":true,"notice_hours":0}},"protect_final_active_owner":true,"root_is_owner":false}'::jsonb,
            statement_timestamp(), statement_timestamp(), statement_timestamp()
          WHERE NOT EXISTS (
            SELECT 1 FROM public.owner_governance_policies
            WHERE version = 'qualified-majority-v2'
          );
        SQL

        module_function

        def apply!(path)
          structure = File.read(path)
          return unless structure.include?(ACTIVATION_MIGRATION_VERSION)

          REQUIRED_DUMP_FRAGMENTS.each do |fragment|
            raise "structure dump is missing required object: #{fragment}" unless structure.include?(fragment)
          end
          raise "structure dump already contains the security supplement" if structure.include?(SUPPLEMENT_MARKER)
          unless structure.scan(DUMP_COMPLETE).length == 1
            raise "structure dump must contain exactly one completion marker"
          end

          supplement = SUPPLEMENT
          if structure.include?(PLATFORM_ADMINISTRATION_MIGRATION_VERSION)
            supplement = "#{supplement}\n\n#{PLATFORM_GOVERNANCE_POLICY}"
          end
          File.write(path, structure.sub(DUMP_COMPLETE, "#{supplement}\n\n#{DUMP_COMPLETE}"))
        end
      end
    end
  end
end

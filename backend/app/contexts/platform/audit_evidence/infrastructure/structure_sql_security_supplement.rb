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
          "CREATE TABLE public.brand_audit_event_catalog ("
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

          #{CatalogCommercialRegistrations.catalog_insert_sql(catalog_table: "public.brand_audit_event_catalog")}

          #{CatalogIntegrityRegistrations.catalog_insert_sql(catalog_table: "public.brand_audit_event_catalog")}

          #{PosOrderRegistrations.catalog_insert_sql(catalog_table: "public.brand_audit_event_catalog")}

          #{PosPaymentRegistrations.catalog_insert_sql(catalog_table: "public.brand_audit_event_catalog")}

          #{PosPaymentReconciliationRegistrations.catalog_insert_sql(catalog_table: "public.brand_audit_event_catalog")}

          #{PosPaymentBankSettlementRegistration.catalog_insert_sql(catalog_table: "public.brand_audit_event_catalog")}

          #{PosPaymentRefundRegistrations.catalog_insert_sql(catalog_table: "public.brand_audit_event_catalog")}

          #{PreparationTicketRegistrations.system_catalog_insert_sql(catalog_table: "public.brand_audit_event_catalog")}

          #{PreparationTicketRegistrations.human_catalog_insert_sql(catalog_table: "public.brand_audit_event_catalog")}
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
          end
          File.write(path, structure.sub(DUMP_COMPLETE, "#{supplement}\n\n#{DUMP_COMPLETE}"))
        end
      end
    end
  end
end

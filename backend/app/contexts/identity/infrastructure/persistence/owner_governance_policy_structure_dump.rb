module Identity
  module Infrastructure
    module Persistence
      module OwnerGovernancePolicyStructureDump
        PROVISIONAL_EFFECTIVE_AT = "TIMESTAMPTZ '2026-12-16 03:20:27.763938+00'"
        QUALIFIED_MAJORITY_EFFECTIVE_AT = "TIMESTAMPTZ '2026-12-16 03:20:27.958903+00'"

        module_function

        def dump(connection:)
          rows = policy_rows(connection).to_a
          validate_policy_history!(rows)

          values = rows.map { |row| values_sql(row, connection:) }.join(",\n")
          <<~SQL
            INSERT INTO public.owner_governance_policies (
              id, version, status, addition_rule, removal_rule,
              root_countersign_removal, protect_final_active_owner, rules,
              effective_from, retired_at, created_at, updated_at
            ) VALUES
            #{values};
          SQL
        end

        def policy_rows(connection)
          connection.select_all(<<~SQL)
            SELECT version, status, addition_rule, removal_rule,
                   root_countersign_removal, protect_final_active_owner, rules,
                   effective_from, retired_at
            FROM public.owner_governance_policies
            ORDER BY effective_from, version
          SQL
        end
        private_class_method :policy_rows

        def validate_policy_history!(rows)
          policies = rows.index_by { |row| row.fetch("version") }
          provisional = policies["provisional-v1"]
          qualified_majority = policies["qualified-majority-v2"]
          valid = rows.size == 2 &&
            provisional&.fetch("status") == "retired" &&
            qualified_majority&.fetch("status") == "approved" &&
            provisional["effective_from"] < provisional["retired_at"] &&
            provisional["retired_at"] == qualified_majority["effective_from"] &&
            qualified_majority["retired_at"].nil?
          return if valid

          raise "Migration replay is missing required Owner governance policy history or continuity"
        end
        private_class_method :validate_policy_history!

        def values_sql(row, connection:)
          values = [
            "gen_random_uuid()",
            connection.quote(row.fetch("version")),
            connection.quote(row.fetch("status")),
            connection.quote(row.fetch("addition_rule")),
            connection.quote(row.fetch("removal_rule")),
            row.fetch("root_countersign_removal") ? "TRUE" : "FALSE",
            row.fetch("protect_final_active_owner") ? "TRUE" : "FALSE",
            "#{connection.quote(serialized_rules(row.fetch('rules')))}::jsonb",
            effective_from_sql(row),
            retired_at_sql(row),
            effective_from_sql(row),
            updated_at_sql(row)
          ]
          "  (#{values.join(', ')})"
        end
        private_class_method :values_sql

        def effective_from_sql(row)
          timeline_value(row, provisional: PROVISIONAL_EFFECTIVE_AT)
        end
        private_class_method :effective_from_sql

        def retired_at_sql(row)
          return "NULL" unless row.fetch("version") == "provisional-v1"

          QUALIFIED_MAJORITY_EFFECTIVE_AT
        end
        private_class_method :retired_at_sql

        def updated_at_sql(row)
          timeline_value(row, provisional: QUALIFIED_MAJORITY_EFFECTIVE_AT)
        end
        private_class_method :updated_at_sql

        def timeline_value(row, provisional:)
          if row.fetch("version") == "provisional-v1"
            provisional
          else
            QUALIFIED_MAJORITY_EFFECTIVE_AT
          end
        end
        private_class_method :timeline_value

        def serialized_rules(rules)
          rules.is_a?(String) ? rules : rules.to_json
        end
        private_class_method :serialized_rules
      end
    end
  end
end

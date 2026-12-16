module Identity
  module Infrastructure
    module Persistence
      module OwnerGovernancePolicyStructureDump
        module_function

        def dump(connection:)
          rows = policy_rows(connection)
          return "" if rows.empty?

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
                   retired_at
            FROM public.owner_governance_policies
            ORDER BY effective_from, version
          SQL
        end
        private_class_method :policy_rows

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
            "statement_timestamp()",
            row["retired_at"] ? "statement_timestamp()" : "NULL",
            "statement_timestamp()",
            "statement_timestamp()"
          ]
          "  (#{values.join(', ')})"
        end
        private_class_method :values_sql

        def serialized_rules(rules)
          rules.is_a?(String) ? rules : rules.to_json
        end
        private_class_method :serialized_rules
      end
    end
  end
end

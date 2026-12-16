module Identity
  module Infrastructure
    module Persistence
      module OwnerGovernancePolicyStructureDump
        class InvalidPolicyHistory < StandardError; end

        REQUIRED_VERSIONS = %w[provisional-v1 qualified-majority-v2].freeze
        # These evidence-backed instants come from the pre-reconciliation structure at 544eb32b.
        # Fresh migration replays use Time.current, so their execution time is not historical truth.
        CANONICAL_PROVISIONAL_EFFECTIVE_AT = "TIMESTAMPTZ '2026-12-16 03:20:27.763938+00'"
        CANONICAL_QUALIFIED_MAJORITY_EFFECTIVE_AT = "TIMESTAMPTZ '2026-12-16 03:20:27.958903+00'"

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
          versions = rows.map do |row|
            row.fetch("version")
          rescue KeyError
            raise InvalidPolicyHistory, "Owner governance policy row is missing version"
          end
          duplicate = versions.tally.find { |_version, count| count > 1 }&.first
          if duplicate
            raise InvalidPolicyHistory,
              "Owner governance policy history contains duplicate version #{duplicate}"
          end

          missing = REQUIRED_VERSIONS - versions
          unless missing.empty?
            raise InvalidPolicyHistory,
              "Owner governance policy history is missing #{missing.join(' and ')}"
          end

          unexpected = versions - REQUIRED_VERSIONS
          unless unexpected.empty?
            raise InvalidPolicyHistory,
              "Owner governance policy history contains unexpected version #{unexpected.join(', ')}"
          end

          policies = rows.index_by { |row| row.fetch("version") }
          provisional = policies.fetch("provisional-v1")
          qualified_majority = policies.fetch("qualified-majority-v2")
          unless provisional.fetch("status", nil) == "retired"
            raise InvalidPolicyHistory, "provisional-v1 must be retired"
          end
          unless qualified_majority.fetch("status", nil) == "approved" &&
              qualified_majority.fetch("retired_at", nil).nil?
            raise InvalidPolicyHistory, "qualified-majority-v2 must be the approved current policy"
          end

          provisional_effective = required_timestamp!(provisional, "effective_from")
          provisional_retired = required_timestamp!(provisional, "retired_at")
          qualified_effective = required_timestamp!(qualified_majority, "effective_from")
          unless provisional_effective < provisional_retired
            raise InvalidPolicyHistory,
              "provisional-v1 retired_at must be after effective_from"
          end
          if provisional_retired > qualified_effective
            raise InvalidPolicyHistory,
              "Owner governance policy history overlaps between provisional-v1 and qualified-majority-v2"
          end
          if provisional_retired < qualified_effective
            raise InvalidPolicyHistory,
              "Owner governance policy history has a gap between provisional-v1 and qualified-majority-v2"
          end
        end
        private_class_method :validate_policy_history!

        def required_timestamp!(policy, attribute)
          value = policy.fetch(attribute, nil)
          return value if timestamp?(value)

          raise InvalidPolicyHistory,
            "#{policy.fetch('version', 'unknown policy')} #{attribute} must be a timestamp"
        end
        private_class_method :required_timestamp!

        def timestamp?(value)
          value.is_a?(Time) || value.is_a?(DateTime) ||
            (defined?(ActiveSupport::TimeWithZone) && value.is_a?(ActiveSupport::TimeWithZone))
        end
        private_class_method :timestamp?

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
          timeline_value(row, provisional: CANONICAL_PROVISIONAL_EFFECTIVE_AT)
        end
        private_class_method :effective_from_sql

        def retired_at_sql(row)
          return "NULL" unless row.fetch("version") == "provisional-v1"

          CANONICAL_QUALIFIED_MAJORITY_EFFECTIVE_AT
        end
        private_class_method :retired_at_sql

        def updated_at_sql(row)
          timeline_value(row, provisional: CANONICAL_QUALIFIED_MAJORITY_EFFECTIVE_AT)
        end
        private_class_method :updated_at_sql

        def timeline_value(row, provisional:)
          if row.fetch("version") == "provisional-v1"
            provisional
          else
            CANONICAL_QUALIFIED_MAJORITY_EFFECTIVE_AT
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

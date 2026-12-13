module Identity
  module Infrastructure
    module Adapters
      class ActiveRecordBusinessActionAssurance
        include Application::Ports::BusinessActionAssurance

        Result = Application::Ports::BusinessActionAssurance::Result
        Evidence = Application::Contracts::BusinessActionAssuranceEvidence
        SafeReference = Application::Contracts::SafeFailureReference

        def initialize(connection_class: ApplicationRecord)
          @connection_class = connection_class
        end

        def consume(assurance_id:, user_id:, session_id:, organization_id:, branch_id:,
          action_code:, intent:, consumption_reference:, evaluated_at:)
          return Result.insufficient unless valid_inputs?(
            assurance_id:, user_id:, session_id:, organization_id:, branch_id:,
            action_code:, intent:, consumption_reference:, evaluated_at:
          )

          parameters = [
            assurance_id, user_id, session_id, organization_id, branch_id,
            action_code, intent.resource_type, intent.resource_reference,
            intent.approval_decision, intent.digest, consumption_reference,
            evaluated_at.iso8601(6)
          ]
          row = connection_class.connection_pool.with_connection do |connection|
            connection.raw_connection.exec_params(<<~SQL, parameters).first
              SELECT * FROM public.identity_consume_business_action_assurance(
                $1::uuid, $2::uuid, $3::uuid, $4::uuid, $5::uuid,
                $6::varchar, $7::varchar, $8::varchar, $9::varchar,
                $10::varchar, $11::uuid, $12::timestamptz
              )
            SQL
          end
          evidence = row && Evidence.new(
            user_id:, session_id:, organization_id:, branch_id:, action_code:, intent:,
            verified_at: parsed_time(row.fetch("verified_at")),
            expires_at: parsed_time(row.fetch("expires_at")),
            assurance_reference: SafeReference.new(row.fetch("assurance_id"))
          )
          evidence ? Result.consumed(evidence) : Result.insufficient
        rescue PG::Error, ActiveRecord::ActiveRecordError
          Result.unavailable
        end

        private

        attr_reader :connection_class

        def parsed_time(value)
          value.respond_to?(:to_time) ? value.to_time.utc : Time.iso8601(value).utc
        end

        def valid_inputs?(assurance_id:, user_id:, session_id:, organization_id:, branch_id:,
          action_code:, intent:, consumption_reference:, evaluated_at:)
          references = [ assurance_id, user_id, session_id, organization_id, branch_id,
                         consumption_reference ]
          references.all? { |value| SafeReference.valid_value?(value) } &&
            action_code.is_a?(String) && action_code.match?(/\A[a-z][a-z0-9_.:-]{2,119}\z/) &&
            intent.is_a?(Application::Contracts::BusinessActionIntent) &&
            evaluated_at.instance_of?(Time) && evaluated_at.utc?
        end
      end
    end
  end
end

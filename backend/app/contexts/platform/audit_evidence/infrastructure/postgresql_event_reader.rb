module Platform
  module AuditEvidence
    module Infrastructure
      class PostgresqlEventReader
        include Application::Ports::EventReader

        def read_page(organization_reference:, cursor:, limit:)
          validate_common!(organization_reference, limit)
          relation = scoped(organization_reference)
          if cursor
            relation = relation.where(
              "(recorded_at, id) < (?, ?)",
              cursor.recorded_at,
              cursor.event_id.to_s
            )
          end
          relation.order(recorded_at: :desc, id: :desc).limit(limit).map { |record| to_event(record) }
        rescue ActiveRecord::ActiveRecordError, ArgumentError
          raise Application::Ports::EventReader::Unavailable
        end

        def read_bounded_range(organization_reference:, from_recorded_at:, through_recorded_at:, maximum:)
          validate_common!(organization_reference, maximum)
          unless from_recorded_at.instance_of?(Time) && through_recorded_at.instance_of?(Time)
            raise ArgumentError, "range boundaries must be Times"
          end

          scoped(organization_reference)
            .where(recorded_at: from_recorded_at..through_recorded_at)
            .order(recorded_at: :asc, id: :asc)
            .limit(maximum)
            .map { |record| to_event(record) }
        rescue ActiveRecord::ActiveRecordError, ArgumentError
          raise Application::Ports::EventReader::Unavailable
        end

        private

        def scoped(organization_reference)
          Persistence::OrganizationEventRecord.where(organization_id: organization_reference.to_s)
        end

        def validate_common!(organization_reference, limit)
          unless organization_reference.is_a?(Domain::OrganizationReference) &&
              limit.is_a?(Integer) && limit.positive?
            raise ArgumentError, "invalid Organization audit read"
          end
        end

        def to_event(record)
          Application::Contracts::OrganizationEvent.new(
            event_id: record.id,
            organization_id: record.organization_id,
            registration_id: record.registration_id,
            producer_key: record.producer_key,
            event_type: record.event_type,
            event_version: record.event_version,
            occurred_at: record.occurred_at,
            recorded_at: record.recorded_at,
            actor_user_id: record.actor_user_id,
            actor_session_id: record.actor_session_id,
            correlation_id: record.correlation_id,
            causation_id: record.causation_id,
            target_type: record.target_type,
            target_id: record.target_id,
            outcome: record.outcome,
            idempotency_key: record.idempotency_key,
            metadata: record.metadata
          )
        end
      end
    end
  end
end

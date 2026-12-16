module Platform
  module AuditEvidence
    module Infrastructure
      class PostgresqlEventReader
        include Application::Ports::EventReader

        def read_page(brand_reference:, cursor:, limit:)
          validate_common!(brand_reference, limit)
          relation = scoped(brand_reference)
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

        def read_bounded_range(brand_reference:, from_recorded_at:, through_recorded_at:, maximum:)
          validate_common!(brand_reference, maximum)
          unless from_recorded_at.instance_of?(Time) && through_recorded_at.instance_of?(Time)
            raise ArgumentError, "range boundaries must be Times"
          end

          scoped(brand_reference)
            .where(recorded_at: from_recorded_at..through_recorded_at)
            .order(recorded_at: :asc, id: :asc)
            .limit(maximum)
            .map { |record| to_event(record) }
        rescue ActiveRecord::ActiveRecordError, ArgumentError
          raise Application::Ports::EventReader::Unavailable
        end

        private

        def scoped(brand_reference)
          Persistence::BrandEventRecord.where(brand_id: brand_reference.to_s)
        end

        def validate_common!(brand_reference, limit)
          unless brand_reference.is_a?(Domain::BrandReference) &&
              limit.is_a?(Integer) && limit.positive?
            raise ArgumentError, "invalid Brand audit read"
          end
        end

        def to_event(record)
          Application::Contracts::BrandEvent.new(
            event_id: record.id,
            brand_id: record.brand_id,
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

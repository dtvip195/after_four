module Catalog
  module Application
    module UseCases
      class ChangeBranchAvailability
        Result = Data.define(:snapshot, :replayed)

        def initialize(repository:, executor:, id_generator:, clock:)
          @repository = repository
          @executor = executor
          @id_generator = id_generator
          @clock = clock
        end

        def call(
          authorization:, session_secret:, variant_id:, available:, reason:,
          expected_restored_at:, expected_version:, idempotency_key:
        )
          unless Contracts::BranchAvailabilityAuthorization.trusted?(authorization)
            raise ArgumentError, "Availability authorization is invalid"
          end
          organization_id = authorization.organization_id
          branch_id = authorization.branch_id
          actor_id = authorization.actor_id
          key = normalize_key(idempotency_key)
          requested_available = boolean(available)
          canonical_variant_id = canonical_uuid(variant_id)
          normalized_reason = normalize_reason(reason)
          normalized_restored_at = normalize_time(expected_restored_at)
          existing = repository.find_event(branch_id: branch_id, idempotency_key: key)
          if existing
            return replay(
              existing, organization_id, canonical_variant_id, actor_id, requested_available,
              normalized_reason, normalized_restored_at
            )
          end

          snapshot = current_snapshot(organization_id, branch_id, canonical_variant_id)
          version = Integer(expected_version)
          raise Ports::BranchAvailabilityRepository::Stale.new(snapshot.version) unless snapshot.version == version

          executor.call(
            authorization: authorization,
            session_secret: session_secret,
            attributes: {
              id: snapshot.assortment_id,
              variant_id: canonical_variant_id,
              available: requested_available,
              expected_version: version,
              reason: normalized_reason,
              expected_restored_at: normalized_restored_at,
              actor_id: canonical_uuid(actor_id),
              idempotency_key: key,
              event_id: id_generator.call,
              occurred_at: clock.call.to_time.utc
            }
          )
          Result.new(
            snapshot: current_snapshot(organization_id, branch_id, canonical_variant_id),
            replayed: false
          )
        rescue Errors::ResourceNotFound
          raise Ports::BranchAvailabilityRepository::NotFound
        rescue Errors::StaleRecord
          current = current_snapshot(organization_id, branch_id, canonical_variant_id)
          raise Ports::BranchAvailabilityRepository::Stale.new(current.version)
        rescue Errors::ValidationFailed => error
          raise ArgumentError, error.message
        rescue Errors::Conflict
          existing = repository.find_event(branch_id: branch_id, idempotency_key: key)
          raise unless existing

          replay(
            existing, organization_id, canonical_variant_id, actor_id, requested_available,
            normalized_reason, normalized_restored_at
          )
        end

        private

        attr_reader :repository, :executor, :id_generator, :clock

        def current_snapshot(organization_id, branch_id, variant_id)
          snapshot = repository.list(organization_id: organization_id, branch_id: branch_id)
            .find { |candidate| candidate.variant_id == variant_id }
          snapshot || raise(Ports::BranchAvailabilityRepository::NotFound)
        end

        def replay(event, organization_id, variant_id, actor_id, available, reason, restored_at)
          unless event && event.organization_id == organization_id && event.variant_id == variant_id &&
              event.actor_id == actor_id && event.available == available && event.reason == reason &&
              same_time?(event.expected_restored_at, restored_at)
            raise ArgumentError, "Availability idempotency key has different input"
          end
          snapshot = repository.list(organization_id: organization_id, branch_id: event.branch_id)
            .find { |candidate| candidate.variant_id == event.variant_id }
          Result.new(snapshot: snapshot, replayed: true)
        end

        def normalize_key(value)
          text = value.to_s
          raise ArgumentError, "Idempotency key is invalid" unless text.length.between?(16, 200)

          text
        end

        def canonical_uuid(value)
          text = value.to_s.downcase
          raise ArgumentError, "Identity is invalid" unless text.match?(/\A[0-9a-f-]{36}\z/)

          text
        end

        def boolean(value)
          return value if [ true, false ].include?(value)

          raise ArgumentError, "Availability is invalid"
        end

        def normalize_time(value)
          return nil if value.nil? || value == ""

          Time.iso8601(value.to_s)
        end

        def normalize_reason(value)
          return nil if value.nil? || value.to_s.strip.empty?

          reason = value.to_s.strip.gsub(/\s+/, " ")
          raise ArgumentError, "Availability reason is too long" if reason.length > 500

          reason
        end

        def same_time?(left, right)
          return true if left.nil? && right.nil?
          return false if left.nil? || right.nil?

          left.to_time.utc == right.to_time.utc
        end
      end
    end
  end
end

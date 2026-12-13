require "digest"
require "json"

module Operations
  module Application
    module UseCases
      class CreatePrintJob
        Result = Data.define(:snapshot, :replayed)
        DESTINATIONS = {
          "customer_receipt" => "receipt_counter",
          "preparation_ticket" => "preparation_bar"
        }.freeze

        def initialize(repository:, source:, id_generator:, clock:)
          @repository = repository
          @source = source
          @id_generator = id_generator
          @clock = clock
        end

        def call(
          organization_id:, branch_id:, source_kind:, source_id:, actor_id:, idempotency_key:,
          original_print_job_id: nil, reprint_reason: nil
        )
          key = valid_key(idempotency_key)
          requested_original_id = original_print_job_id&.to_s
          requested_reason = normalize_reason(reprint_reason)
          validate_reprint_input!(requested_original_id, requested_reason)
          existing_event = repository.find_event(
            branch_id: branch_id, event_type: "requested", idempotency_key: key
          )
          if existing_event
            return replay(
              existing_event, organization_id, branch_id, source_kind, source_id, actor_id,
              requested_original_id, requested_reason
            )
          end

          document, original_id, reason, original_fingerprint = document_for(
            organization_id: organization_id,
            branch_id: branch_id,
            source_kind: source_kind,
            source_id: source_id,
            original_print_job_id: requested_original_id,
            reprint_reason: requested_reason
          )
          fingerprint = original_fingerprint || Digest::SHA256.hexdigest(JSON.generate(document.snapshot))
          snapshot = repository.create(
            id: id_generator.call,
            organization_id: organization_id,
            branch_id: branch_id,
            original_print_job_id: original_id,
            source_kind: document.source_kind,
            source_id: document.source_id,
            source_number: document.source_number,
            intended_destination: DESTINATIONS.fetch(document.source_kind),
            document_snapshot: document.snapshot,
            document_fingerprint: fingerprint,
            reprint_reason: reason,
            actor_id: actor_id,
            idempotency_key: key,
            occurred_at: clock.call
          )
          Result.new(snapshot: snapshot, replayed: false)
        rescue Ports::PrintJobRepository::DuplicateRequest
          existing_event = repository.find_event(
            branch_id: branch_id, event_type: "requested", idempotency_key: key
          )
          replay(
            existing_event, organization_id, branch_id, source_kind, source_id, actor_id,
            requested_original_id, requested_reason
          )
        end

        private

        attr_reader :repository, :source, :id_generator, :clock

        def document_for(
          organization_id:, branch_id:, source_kind:, source_id:, original_print_job_id:,
          reprint_reason:
        )
          if original_print_job_id
            original = repository.find(
              organization_id: organization_id, branch_id: branch_id, id: original_print_job_id
            )
            raise Ports::PrintJobRepository::NotFound unless original
            unless original.source_kind == source_kind && original.source_id == source_id
              raise ArgumentError, "Reprint source does not match the original Print Job"
            end
            document = Ports::PrintableDocumentSource::Document.new(
              source_kind: original.source_kind,
              source_id: original.source_id,
              source_number: original.source_number,
              snapshot: original.document_snapshot
            )
            return [ document, original.id, reprint_reason, original.document_fingerprint ]
          end

          [ source.fetch(source_kind: source_kind, source_id: source_id, branch_id: branch_id), nil, nil, nil ]
        end

        def replay(
          event, organization_id, branch_id, source_kind, source_id, actor_id,
          original_print_job_id, reprint_reason
        )
          snapshot = event && repository.find(
            organization_id: organization_id, branch_id: branch_id, id: event.job_id
          )
          unless snapshot && snapshot.source_kind == source_kind && snapshot.source_id == source_id &&
              event.actor_id == actor_id && snapshot.original_print_job_id == original_print_job_id &&
              snapshot.reprint_reason == reprint_reason
            raise ArgumentError, "Print request key has different input"
          end

          Result.new(snapshot: snapshot, replayed: true)
        end

        def valid_key(value)
          text = value.to_s
          raise ArgumentError, "Idempotency key is invalid" unless text.length.between?(16, 200)

          text
        end

        def normalize_reason(value)
          return nil if value.nil? || value.to_s.strip.empty?

          reason = value.to_s.strip.gsub(/\s+/, " ")
          raise ArgumentError, "Reason is too long" if reason.length > 500

          reason
        end

        def validate_reprint_input!(original_print_job_id, reprint_reason)
          if original_print_job_id && reprint_reason.nil?
            raise ArgumentError, "Reprint reason is required"
          end
          if original_print_job_id.nil? && reprint_reason
            raise ArgumentError, "Reprint reason requires an original Print Job"
          end
        end
      end
    end
  end
end

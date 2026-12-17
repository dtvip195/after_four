require "digest"
require "json"
require "time"

module Orders
  module Application
    module Queries
      class GetPreparationSnapshot
        Result = Contracts::GetPreparationSnapshotResult
        Port = Ports::PreparationSnapshotReader
        UUID_FORMAT = Domain::ValueObjects::OrderId::UUID_PATTERN
        FINGERPRINT_FORMAT = /\A[0-9a-f]{64}\z/
        SUPPORTED_SCHEMA_VERSION = 2

        def initialize(reader:, branch_brand_resolver:)
          @reader = reader
          @branch_brand_resolver = branch_brand_resolver
        end

        def call(order_id:, lock: false)
          normalized_order_id = canonical_uuid(order_id)
          return Result.inconsistent unless normalized_order_id
          return Result.inconsistent unless lock == true || lock == false

          map_result(reader.find(order_id: normalized_order_id, lock: lock), normalized_order_id)
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :reader, :branch_brand_resolver

        def map_result(read_result, requested_order_id)
          return Result.inconsistent unless read_result.is_a?(Port::Result)
          return Result.not_found if read_result.not_found?
          return Result.inconsistent if read_result.inconsistent?
          return unavailable(read_result.failure_reference) if read_result.unavailable?
          return Result.inconsistent unless read_result.found?
          return Result.inconsistent unless read_result.fact.is_a?(Port::OrderFact)
          return Result.inconsistent unless canonical_uuid(read_result.fact.order_id) == requested_order_id
          return Result.unsupported if unsupported?(read_result.fact)
          return Result.inconsistent unless valid_order_fact?(read_result.fact)

          brand_result = branch_brand_resolver.resolve(branch_id: read_result.fact.branch_id)
          return Result.inconsistent unless brand_result.is_a?(Ports::BranchBrandResolver::Result)
          return Result.not_found if brand_result.not_found?
          return Result.inconsistent if brand_result.inconsistent?
          return unavailable(brand_result.failure_reference) if brand_result.unavailable?
          return Result.inconsistent unless brand_result.found?
          brand_id = canonical_uuid(brand_result.brand_id)
          return Result.inconsistent unless brand_id

          items = read_result.fact.items.map { |item| build_item(item) }
          return Result.inconsistent if items.any?(&:nil?)

          fingerprint = snapshot_fingerprint(read_result.fact, brand_id, items)
          Result.found(
            Contracts::PreparationOrderSnapshot.new(
              order_id: requested_order_id,
              brand_id: brand_id,
              branch_id: read_result.fact.branch_id.downcase,
              order_number: read_result.fact.order_number,
              channel: read_result.fact.channel,
              table_reference: read_result.fact.table_reference,
              status: read_result.fact.status,
              commercial_schema_version: read_result.fact.commercial_schema_version,
              created_at: read_result.fact.created_at,
              confirmed_at: read_result.fact.confirmed_at,
              lock_version: read_result.fact.lock_version,
              items: items,
              source_snapshot_fingerprint: fingerprint
            )
          )
        end

        def unavailable(reference)
          return Result.inconsistent unless reference.is_a?(Contracts::SafeFailureReference)

          Result.unavailable(reference)
        end

        def unsupported?(fact)
          fact.commercial_schema_version != SUPPORTED_SCHEMA_VERSION ||
            !fact.items.is_a?(Array) || fact.items.empty?
        end

        def valid_order_fact?(fact)
          canonical_uuid(fact.branch_id) && fact.status == "confirmed" &&
            Domain::ValueObjects::ServiceChannel::VALUES.include?(fact.channel) &&
            valid_table_reference?(fact) &&
            fact.order_number.is_a?(String) && !fact.order_number.strip.empty? &&
            fact.created_at.respond_to?(:to_time) && fact.confirmed_at.is_a?(Time) &&
            fact.created_at.to_time <= fact.confirmed_at && fact.lock_version.is_a?(Integer) &&
            fact.lock_version >= 0 && fact.items.all? { |item| item.is_a?(Port::ItemFact) }
        end

        def build_item(item)
          return unless valid_item_fact?(item)

          Contracts::PreparationItemSnapshot.new(
            source_order_item_id: item.source_order_item_id.downcase.freeze,
            product_id: item.product_id.downcase.freeze,
            product_name: item.product_name.dup.freeze,
            variant_id: item.variant_id.downcase.freeze,
            variant_name: item.variant_name.dup.freeze,
            modifier_snapshot: deep_copy(item.modifier_snapshot),
            quantity: item.quantity,
            note: item.note&.dup&.freeze,
            confirmed_at: item.confirmed_at,
            price_version_id: item.price_version_id.downcase.freeze,
            publication_decision_reference: item.publication_decision_reference.dup.freeze,
            quote_evidence_fingerprint: item.quote_evidence_fingerprint.dup.freeze
          ).freeze
        end

        def valid_item_fact?(item)
          [ item.source_order_item_id, item.product_id, item.variant_id, item.price_version_id ].all? do |id|
            canonical_uuid(id)
          end && required_text?(item.product_name) && required_text?(item.variant_name) &&
            item.modifier_snapshot.is_a?(Array) && json_value?(item.modifier_snapshot) &&
            item.quantity.is_a?(Integer) && item.quantity.positive? &&
            (item.note.nil? || (required_text?(item.note) && item.note.length <= 500)) &&
            item.confirmed_at.is_a?(Time) && required_text?(item.publication_decision_reference) &&
            item.quote_evidence_fingerprint.is_a?(String) &&
            item.quote_evidence_fingerprint.match?(FINGERPRINT_FORMAT)
        end

        def snapshot_fingerprint(fact, brand_id, items)
          payload = [
            "after_four.orders.preparation_snapshot.v2",
            fact.order_id.downcase,
            brand_id,
            fact.branch_id.downcase,
            fact.order_number,
            fact.channel,
            fact.table_reference,
            fact.status,
            fact.commercial_schema_version,
            fact.confirmed_at.utc.iso8601(6),
            fact.lock_version,
            items.map do |item|
              [
                item.source_order_item_id,
                item.product_id,
                item.product_name,
                item.variant_id,
                item.variant_name,
                item.modifier_snapshot,
                item.quantity,
                item.note,
                item.confirmed_at.utc.iso8601(6),
                item.price_version_id,
                item.publication_decision_reference,
                item.quote_evidence_fingerprint
              ]
            end
          ]
          Digest::SHA256.hexdigest(JSON.generate(payload))
        end

        def canonical_uuid(value)
          return unless value.is_a?(String)

          canonical = value.downcase
          canonical if canonical.match?(UUID_FORMAT)
        end

        def required_text?(value)
          value.is_a?(String) && !value.strip.empty?
        end

        def valid_table_reference?(fact)
          return fact.table_reference.nil? unless fact.channel == "dine_in"
          return true if fact.table_reference.nil?

          Domain::ValueObjects::TableReference.new(fact.table_reference)
          true
        rescue ArgumentError
          false
        end

        def json_value?(value)
          case value
          when Hash
            value.all? { |key, item| key.is_a?(String) && json_value?(item) }
          when Array
            value.all? { |item| json_value?(item) }
          when String, Integer, Float, TrueClass, FalseClass, NilClass
            true
          else
            false
          end
        end

        def deep_copy(value)
          case value
          when Hash
            value.each_with_object({}) do |(key, item), copy|
              copy[key.dup.freeze] = deep_copy(item)
            end.freeze
          when Array
            value.map { |item| deep_copy(item) }.freeze
          when String
            value.dup.freeze
          else
            value
          end
        end
      end
    end
  end
end

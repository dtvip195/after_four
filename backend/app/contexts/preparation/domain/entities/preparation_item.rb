module Preparation
  module Domain
    module Entities
      class PreparationItem
        STATUSES = %w[queued in_progress completed].freeze
        UUID_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/

        attr_reader :id, :source_order_item_id, :product_id, :product_name, :variant_id,
          :variant_name, :modifier_snapshot, :source_confirmed_at, :source_price_version_id,
          :source_publication_decision_reference, :source_quote_evidence_fingerprint,
          :quantity, :note, :status, :started_by_actor_id,
          :started_at, :completed_by_actor_id, :completed_at, :created_at, :updated_at

        def self.queued(
          id:, source_order_item_id:, product_id:, product_name:, variant_id:, variant_name:,
          modifier_snapshot:, source_confirmed_at:, source_price_version_id:,
          source_publication_decision_reference:, source_quote_evidence_fingerprint:,
          quantity:, note:, created_at:
        )
          new(
            id: id,
            source_order_item_id: source_order_item_id,
            product_id: product_id,
            product_name: product_name,
            variant_id: variant_id,
            variant_name: variant_name,
            modifier_snapshot: modifier_snapshot,
            source_confirmed_at: source_confirmed_at,
            source_price_version_id: source_price_version_id,
            source_publication_decision_reference: source_publication_decision_reference,
            source_quote_evidence_fingerprint: source_quote_evidence_fingerprint,
            quantity: quantity,
            note: note,
            status: "queued",
            started_by_actor_id: nil,
            started_at: nil,
            completed_by_actor_id: nil,
            completed_at: nil,
            created_at: created_at,
            updated_at: created_at
          )
        end

        def initialize(
          id:, source_order_item_id:, product_id:, product_name:, variant_id:, variant_name:,
          modifier_snapshot:, source_confirmed_at:, source_price_version_id:,
          source_publication_decision_reference:, source_quote_evidence_fingerprint:,
          quantity:, note:, status:, started_by_actor_id:, started_at:,
          completed_by_actor_id:, completed_at:, created_at:, updated_at:
        )
          @id = uuid(id, "Preparation Item identity")
          @source_order_item_id = uuid(source_order_item_id, "Source Order Item identity")
          @product_id = uuid(product_id, "Product identity")
          @product_name = required_text(product_name, "Preparation Item product name")
          @variant_id = uuid(variant_id, "Variant identity")
          @variant_name = required_text(variant_name, "Preparation Item variant name")
          @modifier_snapshot = immutable_json(modifier_snapshot)
          @source_confirmed_at = required_time(source_confirmed_at, "Source Order Item confirmation timestamp")
          @source_price_version_id = uuid(source_price_version_id, "Source Price Version identity")
          @source_publication_decision_reference = uuid(
            source_publication_decision_reference,
            "Source publication decision identity"
          )
          fingerprint = source_quote_evidence_fingerprint.to_s
          unless fingerprint.match?(/\A[0-9a-f]{64}\z/)
            raise ArgumentError, "Source quote fingerprint is invalid"
          end
          @source_quote_evidence_fingerprint = fingerprint.freeze
          unless quantity.is_a?(Integer) && quantity.positive?
            raise ArgumentError, "Preparation Item quantity must be positive"
          end
          @quantity = quantity
          @note = optional_note(note)
          raise ArgumentError, "Preparation Item status is invalid" unless STATUSES.include?(status)

          @status = status
          @started_by_actor_id = optional_uuid(started_by_actor_id, "Preparation Item start actor")
          @started_at = started_at
          @completed_by_actor_id = optional_uuid(completed_by_actor_id, "Preparation Item completion actor")
          @completed_at = completed_at
          @created_at = required_time(created_at, "Preparation Item creation timestamp")
          @updated_at = required_time(updated_at, "Preparation Item update timestamp")
          validate_lifecycle!
        end

        def start(actor_id:, now:)
          unless status == "queued"
            raise Errors::RuleViolation.new(
              "invalid_state_transition",
              "Preparation Item cannot be started from its current state"
            )
          end

          @started_by_actor_id = uuid(actor_id, "Preparation Item start actor")
          @started_at = required_time(now, "Preparation Item start timestamp")
          @status = "in_progress"
          @updated_at = started_at
          self
        end

        def complete(actor_id:, now:)
          unless status == "in_progress"
            raise Errors::RuleViolation.new(
              "invalid_state_transition",
              "Preparation Item cannot be completed from its current state"
            )
          end

          @completed_by_actor_id = uuid(actor_id, "Preparation Item completion actor")
          @completed_at = required_time(now, "Preparation Item completion timestamp")
          @status = "completed"
          @updated_at = completed_at
          self
        end

        private

        def uuid(value, label)
          canonical = value.to_s.downcase
          raise ArgumentError, "#{label} must be a UUID" unless canonical.match?(UUID_FORMAT)

          canonical.freeze
        end

        def optional_uuid(value, label)
          value.nil? ? nil : uuid(value, label)
        end

        def required_text(value, label)
          text = value.to_s.strip
          raise ArgumentError, "#{label} is required" if text.empty?

          text.freeze
        end

        def optional_note(value)
          return if value.nil?

          text = value.to_s.strip
          raise ArgumentError, "Preparation Item note is invalid" if text.empty? || text.length > 500

          text.freeze
        end

        def immutable_json(value)
          raise ArgumentError, "Preparation Item modifier snapshot must be an Array" unless value.instance_of?(Array)

          deep_copy(value).freeze
        end

        def deep_copy(value)
          case value
          when Hash
            value.each_with_object({}) do |(key, item), copy|
              copy[key.to_s.freeze] = deep_copy(item)
            end.freeze
          when Array
            value.map { |item| deep_copy(item) }.freeze
          when String
            value.dup.freeze
          when Integer, Float, TrueClass, FalseClass, NilClass
            value
          else
            raise ArgumentError, "Preparation Item modifier snapshot is invalid"
          end
        end

        def required_time(value, label)
          raise ArgumentError, "#{label} is required" unless value.is_a?(Time)

          value
        end

        def validate_lifecycle!
          start_pair = started_by_actor_id.nil? == started_at.nil?
          completion_pair = completed_by_actor_id.nil? == completed_at.nil?
          raise ArgumentError, "Preparation Item start evidence is incomplete" unless start_pair
          raise ArgumentError, "Preparation Item completion evidence is incomplete" unless completion_pair

          valid = case status
          when "queued"
            started_at.nil? && completed_at.nil?
          when "in_progress"
            !started_at.nil? && completed_at.nil?
          when "completed"
            !started_at.nil? && !completed_at.nil?
          end
          raise ArgumentError, "Preparation Item lifecycle evidence is invalid" unless valid
        end
      end
    end
  end
end

require "bigdecimal"

module Inventory
  module Domain
    class RecipeVersion
      Component = Data.define(:material_id, :quantity, :unit, :base_quantity, :base_unit)
      UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/
      STATUSES = %w[draft submitted approved effective superseded withdrawn rejected].freeze

      attr_reader :id, :organization_id, :branch_id, :catalog_variant_id, :version_number,
        :yield_quantity, :yield_unit, :components, :evidence_reference, :status,
        :servings_yield,
        :created_by_actor_id, :submitted_by_actor_id, :approved_by_actor_id,
        :effective_at, :superseded_at, :lock_version, :created_at, :updated_at

      def self.draft(**attributes)
        new(**attributes, status: "draft", submitted_by_actor_id: nil,
          approved_by_actor_id: nil, effective_at: nil, superseded_at: nil,
          lock_version: 0, updated_at: attributes.fetch(:created_at))
      end

      def initialize(
        id:, organization_id:, branch_id:, catalog_variant_id:, version_number:,
        yield_quantity:, yield_unit:, servings_yield:, components:, evidence_reference:, created_by_actor_id:,
        created_at:, status:, submitted_by_actor_id:, approved_by_actor_id:, effective_at:,
        superseded_at:, lock_version:, updated_at:
      )
        @id = uuid(id)
        @organization_id = uuid(organization_id)
        @branch_id = uuid(branch_id)
        @catalog_variant_id = uuid(catalog_variant_id)
        @version_number = positive_integer(version_number)
        yield_measurement = Measurement.new(quantity: yield_quantity, unit: yield_unit)
        @yield_quantity = yield_measurement.quantity
        @yield_unit = yield_measurement.unit
        @servings_yield = positive_decimal(servings_yield, "Recipe serving yield must be positive")
        @components = normalize_components(components)
        @evidence_reference = required_text(evidence_reference, 200, "Recipe evidence is required")
        @created_by_actor_id = uuid(created_by_actor_id)
        @status = status.to_s
        raise Errors::RuleViolation.new("invalid_recipe_status", "Recipe status is invalid") unless STATUSES.include?(@status)

        @submitted_by_actor_id = optional_uuid(submitted_by_actor_id)
        @approved_by_actor_id = optional_uuid(approved_by_actor_id)
        @effective_at = effective_at
        @superseded_at = superseded_at
        @lock_version = Integer(lock_version)
        @created_at = required_time(created_at)
        @updated_at = required_time(updated_at)
        validate_state!
      rescue ArgumentError, TypeError => error
        raise error if error.is_a?(Errors::RuleViolation)

        raise Errors::RuleViolation.new("invalid_recipe", "Recipe data is invalid")
      end

      def submit(actor_id:, expected_version:, now:)
        transition!(from: "draft", to: "submitted", expected_version:, now:)
        @submitted_by_actor_id = uuid(actor_id)
        self
      end

      def approve(actor_id:, expected_version:, now:)
        unless status == "submitted"
          raise Errors::RuleViolation.new("invalid_recipe_transition", "Recipe must be submitted before approval")
        end
        transition!(from: "submitted", to: "approved", expected_version:, now:)
        @approved_by_actor_id = uuid(actor_id)
        self
      end

      def activate(expected_version:, effective_at:, now:)
        effective = required_time(effective_at)
        if effective < required_time(now)
          raise Errors::RuleViolation.new("invalid_effective_time", "Recipe effective time cannot be in the past")
        end
        transition!(from: "approved", to: "effective", expected_version:, now:)
        @effective_at = effective
        self
      end

      def supersede(expected_version:, now:)
        transition!(from: "effective", to: "superseded", expected_version:, now:)
        @superseded_at = required_time(now)
        self
      end

      private

      def normalize_components(values)
        unless values.is_a?(Array) && values.any?
          raise Errors::RuleViolation.new("recipe_components_missing", "Recipe requires components")
        end
        components = values.map do |value|
          measurement = Measurement.new(quantity: value.fetch(:quantity), unit: value.fetch(:unit))
          Component.new(material_id: uuid(value.fetch(:material_id)), quantity: measurement.quantity,
            unit: measurement.unit, base_quantity: measurement.base_quantity,
            base_unit: measurement.base_unit)
        rescue KeyError
          raise Errors::RuleViolation.new("invalid_recipe_component", "Recipe component is invalid")
        end
        if components.map(&:material_id).uniq.length != components.length
          raise Errors::RuleViolation.new("duplicate_recipe_component", "Recipe material is duplicated")
        end
        components.freeze
      end

      def transition!(from:, to:, expected_version:, now:)
        unless lock_version == Integer(expected_version)
          raise Errors::RuleViolation.new("concurrent_modification", "Recipe version is stale",
            details: { current_version: lock_version })
        end
        unless status == from
          raise Errors::RuleViolation.new("invalid_recipe_transition", "Recipe cannot transition from #{status}")
        end
        @status = to
        @lock_version += 1
        @updated_at = required_time(now)
      rescue ArgumentError, TypeError
        raise Errors::RuleViolation.new("invalid_request", "Recipe version is invalid")
      end

      def validate_state!
        valid = case status
        when "draft" then submitted_by_actor_id.nil? && approved_by_actor_id.nil? && effective_at.nil?
        when "submitted" then !submitted_by_actor_id.nil? && approved_by_actor_id.nil? && effective_at.nil?
        when "approved" then !submitted_by_actor_id.nil? && !approved_by_actor_id.nil? && effective_at.nil?
        when "effective" then !submitted_by_actor_id.nil? && !approved_by_actor_id.nil? && !effective_at.nil?
        when "superseded" then !effective_at.nil? && !superseded_at.nil?
        else true
        end
        raise Errors::RuleViolation.new("invalid_recipe_state", "Recipe lifecycle evidence is incomplete") unless valid
      end

      def uuid(value)
        canonical = value.to_s.downcase
        raise Errors::RuleViolation.new("invalid_identity", "Recipe identity is invalid") unless canonical.match?(UUID_PATTERN)
        canonical.freeze
      end

      def optional_uuid(value) = value.nil? ? nil : uuid(value)

      def positive_integer(value)
        number = Integer(value)
        raise ArgumentError unless number.positive?
        number
      end

      def positive_decimal(value, message)
        number = BigDecimal(value.to_s)
        raise ArgumentError unless number.positive?
        number
      rescue ArgumentError, TypeError
        raise Errors::RuleViolation.new("invalid_yield", message)
      end

      def required_text(value, maximum, message)
        text = value.to_s.strip.gsub(/\s+/, " ")
        raise Errors::RuleViolation.new("invalid_evidence", message) if text.empty? || text.length > maximum
        text.freeze
      end

      def required_time(value)
        raise Errors::RuleViolation.new("invalid_time", "Recipe timestamp is required") unless value.is_a?(Time)
        value
      end
    end
  end
end

require "digest"
require "json"

module Identity
  module Application
    module Contracts
      class BusinessActionIntent
        TOKEN_PATTERN = /\A[a-z][a-z0-9_.:-]{1,79}\z/
        REFERENCE_PATTERN = /\A[^[:cntrl:]]{1,160}\z/
        MAXIMUM_ATTRIBUTES_BYTES = 8_192

        attr_reader :resource_type, :resource_reference, :approval_decision,
          :attributes, :digest

        def initialize(resource_type:, resource_reference:, approval_decision:, attributes: {})
          @resource_type = token(resource_type, :resource_type)
          @resource_reference = reference(resource_reference)
          @approval_decision = token(approval_decision, :approval_decision)
          raise ArgumentError, "action intent attributes must be an object" unless attributes.is_a?(Hash)

          @attributes = canonical_value(attributes, depth: 0)
          serialized = JSON.generate(canonical_document)
          raise ArgumentError, "action intent is too large" if serialized.bytesize > MAXIMUM_ATTRIBUTES_BYTES

          @digest = Digest::SHA256.hexdigest(serialized).freeze
          freeze
        end

        def matches?(resource_type:, resource_reference:, approval_decision:, intent_digest:)
          self.resource_type == resource_type && self.resource_reference == resource_reference &&
            self.approval_decision == approval_decision && digest == intent_digest
        end

        def canonical_document
          {
            "approval_decision" => approval_decision,
            "attributes" => attributes,
            "resource_reference" => resource_reference,
            "resource_type" => resource_type
          }.freeze
        end

        private

        def token(value, name)
          unless value.is_a?(String) && value.match?(TOKEN_PATTERN)
            raise ArgumentError, "#{name} is malformed"
          end

          value.dup.freeze
        end

        def reference(value)
          unless value.is_a?(String) && value == value.strip && value.match?(REFERENCE_PATTERN)
            raise ArgumentError, "resource_reference is malformed"
          end

          value.dup.freeze
        end

        def canonical_value(value, depth:)
          raise ArgumentError, "action intent is too deeply nested" if depth > 6

          case value
          when Hash
            value.each_with_object({}) do |(key, nested), result|
              unless key.is_a?(String) && key.match?(/\A[a-z][a-z0-9_]{0,79}\z/)
                raise ArgumentError, "action intent key is malformed"
              end
              result[key.dup.freeze] = canonical_value(nested, depth: depth + 1)
            end.sort.to_h.freeze
          when Array
            raise ArgumentError, "action intent array is too large" if value.length > 50

            value.map { |nested| canonical_value(nested, depth: depth + 1) }.freeze
          when String
            raise ArgumentError, "action intent string is malformed" if
              value.bytesize > 1_000 || value.match?(/[[:cntrl:]]/)

            value.dup.freeze
          when Integer, TrueClass, FalseClass, NilClass
            value
          else
            raise ArgumentError, "action intent value is unsupported"
          end
        end
      end
    end
  end
end

module Catalog
  module Domain
    module Services
      class BranchAvailabilityTransition
        MAX_REASON_LENGTH = 500

        def evaluate(current_available:, requested_available:, reason:)
          unless [ true, false ].include?(current_available) && [ true, false ].include?(requested_available)
            raise ArgumentError, "Availability must be boolean"
          end
          raise ArgumentError, "Availability is already in the requested state" if current_available == requested_available

          normalized_reason = normalize_reason(reason)
          if !requested_available && normalized_reason.nil?
            raise ArgumentError, "An unavailability reason is required"
          end
          { reason: normalized_reason }.freeze
        end

        private

        def normalize_reason(reason)
          return nil if reason.nil? || reason.to_s.strip.empty?

          value = reason.to_s.strip.gsub(/\s+/, " ")
          raise ArgumentError, "Availability reason is too long" if value.length > MAX_REASON_LENGTH

          value.freeze
        end
      end
    end
  end
end

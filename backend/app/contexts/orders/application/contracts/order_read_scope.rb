module Orders
  module Application
    module Contracts
      class OrderReadScope
        MODES = %i[all current_business_day].freeze
        ISSUANCE_MARKER = Object.new.freeze
        private_constant :ISSUANCE_MARKER

        attr_reader :mode, :branch_id, :starts_at, :ends_at

        def self.trusted?(value)
          value.instance_of?(self) && value.frozen? &&
            value.__send__(:issued_with?, ISSUANCE_MARKER)
        end

        class << self
          private

          def issue(**attributes)
            new(**attributes, issuance_marker: ISSUANCE_MARKER)
          end

          private :new
        end

        private

        def initialize(mode:, branch_id:, starts_at: nil, ends_at: nil, issuance_marker:)
          raise ArgumentError, "untrusted Order read scope" unless issuance_marker.equal?(ISSUANCE_MARKER)
          raise ArgumentError, "Order read scope mode is invalid" unless MODES.include?(mode)
          unless BranchReference::UUID_PATTERN.match?(branch_id.to_s)
            raise ArgumentError, "Order read scope Branch must be a canonical UUID"
          end

          validate_time_bounds!(mode, starts_at, ends_at)
          @mode = mode
          @branch_id = branch_id.to_s.downcase.freeze
          @starts_at = starts_at&.to_time&.utc&.freeze
          @ends_at = ends_at&.to_time&.utc&.freeze
          @issuance_marker = issuance_marker
          freeze
        end

        def validate_time_bounds!(mode, starts_at, ends_at)
          if mode == :all
            raise ArgumentError, "unrestricted Order scope cannot have time bounds" if starts_at || ends_at
            return
          end

          unless starts_at.respond_to?(:to_time) && ends_at.respond_to?(:to_time) &&
              starts_at.to_time < ends_at.to_time
            raise ArgumentError, "current-day Order scope requires ordered time bounds"
          end
        end

        def issued_with?(marker)
          @issuance_marker.equal?(marker)
        end

        def initialize_copy(_source)
          raise TypeError, "OrderReadScope cannot be copied"
        end
      end
    end
  end
end

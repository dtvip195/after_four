module Preparation
  module Application
    module Contracts
      class OrderVisibilityScope
        MODES = %i[all current_business_day].freeze

        attr_reader :mode, :branch_id, :starts_at, :ends_at

        def initialize(mode:, branch_id:, starts_at: nil, ends_at: nil)
          raise ArgumentError, "invalid Preparation Order visibility mode" unless MODES.include?(mode)
          unless BranchReference::UUID_PATTERN.match?(branch_id.to_s)
            raise ArgumentError, "invalid Preparation Order visibility Branch"
          end
          if mode == :current_business_day
            unless starts_at.respond_to?(:to_time) && ends_at.respond_to?(:to_time) &&
                starts_at.to_time < ends_at.to_time
              raise ArgumentError, "current business day visibility requires ordered bounds"
            end
          elsif starts_at || ends_at
            raise ArgumentError, "unbounded visibility cannot contain time bounds"
          end

          @mode = mode
          @branch_id = branch_id.to_s.downcase.freeze
          @starts_at = starts_at&.to_time&.utc&.freeze
          @ends_at = ends_at&.to_time&.utc&.freeze
          freeze
        end
      end
    end
  end
end

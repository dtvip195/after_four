module Orders
  module Domain
    module Policies
      class OrderVisibilityPolicy
        AUTHORITY_KINDS = %i[permission_profile brand_ownership].freeze

        HISTORY_READ_CAPABILITY = "pos.orders.history.read".freeze

        def scope_for(authority_kind:, granted_capabilities:)
          raise ArgumentError, "Order visibility authority is invalid" unless AUTHORITY_KINDS.include?(authority_kind)
          return :all if authority_kind == :brand_ownership
          return :all if Array(granted_capabilities).include?(HISTORY_READ_CAPABILITY)

          :current_business_day
        end
      end
    end
  end
end

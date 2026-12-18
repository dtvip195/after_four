module Api
  module V1
    class AuthorizedQueryScope
      ISSUANCE_MARKER = Object.new.freeze
      private_constant :ISSUANCE_MARKER

      attr_reader :entry, :principal, :authorization, :order_read_scope,
        :brand_id, :branch_id, :resource, :authority_contract, :expected_capability,
        :visibility_scope

      def self.trusted?(value)
        value.instance_of?(self) && value.frozen? && value.__send__(:issued_with?, ISSUANCE_MARKER)
      end

      class << self
        private

        def issue(request)
          new(request, issuance_marker: ISSUANCE_MARKER)
        end

        private :new
      end

      private

      def initialize(request, issuance_marker:)
        unless issuance_marker.equal?(ISSUANCE_MARKER) &&
            request.instance_of?(AuthorizationRequest) && request.scope_required
          raise ArgumentError, "query scope must be issued from an authorized collection request"
        end

        @entry = request.entry
        @principal = request.principal
        @authorization = request.authorization
        @order_read_scope = request.order_read_scope
        @brand_id = request.brand_id
        @branch_id = request.branch_id
        @resource = request.resource
        @authority_contract = request.authority_contract
        @expected_capability = request.expected_capability
        @visibility_scope = request.visibility_scope
        @issuance_marker = issuance_marker
        freeze
      end

      def issued_with?(marker) = @issuance_marker.equal?(marker)

      def initialize_copy(_source)
        raise TypeError, "AuthorizedQueryScope cannot be copied"
      end
    end
  end
end

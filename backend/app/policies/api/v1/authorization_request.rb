module Api
  module V1
    class AuthorizationRequest
      attr_reader :entry, :controller_path, :action, :authentication, :resource,
        :principal, :authorization, :order_read_scope, :brand_id, :branch_id,
        :scope_required, :authority_contract, :expected_capability, :capability_discriminator,
        :visibility_scope

      def initialize(entry:, principal:,
        authorization: nil, order_read_scope: nil, brand_id: nil, branch_id: nil,
        scope_required: nil, capability_discriminator: nil)
        unless entry.instance_of?(Api::V1::ApiAuthorizationRegistry::Entry) && entry.protected?
          raise ArgumentError, "authorization entry must be a protected registry entry"
        end
        @entry = entry
        @controller_path = entry.controller_path
        @action = entry.action
        @authentication = entry.authentication
        @authority_contract = entry.authority_contract
        @visibility_scope = entry.visibility_scope
        @capability_discriminator = capability_discriminator&.to_s&.freeze
        @expected_capability = entry.expected_capability_for(@capability_discriminator)
        @resource = entry.resource
        @principal = principal
        @authorization = authorization
        @order_read_scope = order_read_scope
        @brand_id = brand_id&.to_s&.freeze
        @branch_id = branch_id&.to_s&.freeze
        @scope_required = scope_required.nil? ? entry.scope_required : scope_required == true
        raise ArgumentError, "scope contract does not match the registry" unless @scope_required == entry.scope_required
        freeze
      end

      def policy_action = "#{action}?".to_sym
    end
  end
end

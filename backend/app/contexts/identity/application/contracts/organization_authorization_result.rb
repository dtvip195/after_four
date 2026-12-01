module Identity
  module Application
    module Contracts
      class OrganizationAuthorizationResult
        STATUSES = %i[allowed denied dependency_unavailable].freeze

        attr_reader :status, :authorization, :reason

        class << self
          def allowed(authorization)
            unless OrganizationAuthorization.trusted?(authorization)
              raise ArgumentError, "allowed requires trusted OrganizationAuthorization"
            end

            new(status: :allowed, authorization: authorization)
          end

          def denied(reason) = new(status: :denied, reason: reason)
          def dependency_unavailable = new(status: :dependency_unavailable)
        end

        STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

        private

        def initialize(status:, authorization: nil, reason: nil)
          raise ArgumentError, "invalid status" unless STATUSES.include?(status)

          @status = status
          @authorization = authorization
          @reason = reason
          freeze
        end
      end
    end
  end
end

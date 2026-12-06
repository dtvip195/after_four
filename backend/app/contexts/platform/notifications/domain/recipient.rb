require "uri"

module Platform
  module Notifications
    module Domain
      class Recipient
        ROOT_EMAIL = "dat.tlt.1208@gmail.com"
        KINDS = %w[platform_root owner workforce workforce_invitee].freeze
        UUID = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

        attr_reader :kind, :reference, :email

        def self.platform_root
          new(kind: "platform_root", reference: "platform-root", email: ROOT_EMAIL)
        end

        def self.owner(id:, email:)
          new(kind: "owner", reference: id, email:)
        end

        def self.workforce(id:, email: nil)
          new(kind: "workforce", reference: id, email:)
        end

        def self.workforce_invitee(invitation_id:, email:)
          new(kind: "workforce_invitee", reference: invitation_id, email:)
        end

        def initialize(kind:, reference:, email:)
          normalized_kind = String(kind)
          normalized_reference = String(reference)
          normalized_email = email.nil? ? nil : String(email).strip.downcase
          raise ArgumentError, "invalid notification recipient kind" unless KINDS.include?(normalized_kind)
          if normalized_kind == "platform_root"
            unless normalized_reference == "platform-root" && normalized_email == ROOT_EMAIL
              raise ArgumentError, "Platform Root notification recipient is fixed"
            end
          elsif !normalized_reference.match?(UUID)
            raise ArgumentError, "notification recipient reference must be a UUID"
          end
          if normalized_email && !(normalized_email.length <= 254 && URI::MailTo::EMAIL_REGEXP.match?(normalized_email))
            raise ArgumentError, "invalid notification recipient email"
          end

          @kind = normalized_kind.freeze
          @reference = normalized_reference.freeze
          @email = normalized_email&.freeze
          freeze
        end
      end
    end
  end
end

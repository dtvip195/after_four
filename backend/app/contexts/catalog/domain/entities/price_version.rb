module Catalog
  module Domain
    module Entities
      class PriceVersion
        LIFECYCLE_STATUSES = %w[draft submitted published cancelled].freeze
        CURRENCY_CODE = "VND"

        attr_reader :id, :organization_id, :brand_id, :branch_id, :variant_id, :creation_request_id,
          :amount_minor, :currency_code, :lifecycle_status, :effective_from,
          :effective_until, :published_at, :lock_version

        def initialize(
          id:,
          organization_id:,
          brand_id:,
          branch_id:,
          variant_id:,
          creation_request_id:,
          amount_minor:,
          currency_code:,
          lifecycle_status:,
          effective_from:,
          effective_until:,
          published_at:,
          lock_version:
        )
          validate_amount!(amount_minor)
          raise ArgumentError, "Price currency must be VND" unless currency_code == CURRENCY_CODE
          unless LIFECYCLE_STATUSES.include?(lifecycle_status)
            raise ArgumentError, "Price lifecycle status is invalid"
          end
          unless effective_from.instance_of?(Time) &&
              (effective_until.nil? || effective_until.instance_of?(Time))
            raise ArgumentError, "Price effective times must be Time values"
          end
          if effective_until && effective_until <= effective_from
            raise ArgumentError, "Price effective_until must be after effective_from"
          end
          if lifecycle_status == "published" && !published_at.instance_of?(Time)
            raise ArgumentError, "Published Price requires published_at"
          end
          if lifecycle_status != "published" && !published_at.nil?
            raise ArgumentError, "Only a published Price has published_at"
          end

          @id = id
          @organization_id = organization_id
          @brand_id = brand_id
          @branch_id = branch_id
          @variant_id = variant_id
          @creation_request_id = creation_request_id
          @amount_minor = amount_minor
          @currency_code = currency_code.freeze
          @lifecycle_status = lifecycle_status.freeze
          @effective_from = effective_from.dup.utc.freeze
          @effective_until = effective_until&.dup&.utc&.freeze
          @published_at = published_at&.dup&.utc&.freeze
          @lock_version = lock_version
          freeze
        end

        def effective_at?(at)
          lifecycle_status == "published" && at.instance_of?(Time) &&
            effective_from <= at && (effective_until.nil? || at < effective_until)
        end

        private

        def validate_amount!(amount)
          raise ArgumentError, "Price amount must be an integer" unless amount.instance_of?(Integer)
          raise ArgumentError, "Price amount must be positive" unless amount.positive?
        end
      end
    end
  end
end

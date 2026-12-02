module Catalog
  module Application
    module Ports
      module BranchBrandResolver
        class Result
          STATUSES = %i[resolved not_found inconsistent unavailable].freeze
          attr_reader :status, :brand_reference, :failure_reference

          class << self
            def resolved(brand_reference)
              unless brand_reference.instance_of?(Contracts::BrandReference)
                raise ArgumentError, "resolved requires a Catalog Brand reference"
              end

              new(status: :resolved, brand_reference: brand_reference)
            end

            def not_found = new(status: :not_found)
            def inconsistent = new(status: :inconsistent)

            def unavailable(reference)
              unless reference.instance_of?(Contracts::SafeFailureReference)
                raise ArgumentError, "unavailable requires a safe failure reference"
              end

              new(status: :unavailable, failure_reference: reference)
            end
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, brand_reference: nil, failure_reference: nil)
            @status = status
            @brand_reference = brand_reference
            @failure_reference = failure_reference
            freeze
          end
        end

        def resolve(**) = raise NotImplementedError
      end
    end
  end
end

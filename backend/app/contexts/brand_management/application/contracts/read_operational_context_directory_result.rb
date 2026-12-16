module BrandManagement
  module Application
    module Contracts
      class ReadOperationalContextDirectoryResult
        STATUSES = %i[found not_found inconsistent unavailable invalid].freeze

        attr_reader :status, :directory, :failure_reference

        class << self
          def found(directory) = new(status: :found, directory:)
          def not_found = new(status: :not_found)
          def inconsistent = new(status: :inconsistent)
          def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          def invalid = new(status: :invalid)
        end

        STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

        private

        def initialize(status:, directory: nil, failure_reference: nil)
          @status = status
          @directory = directory
          @failure_reference = failure_reference
          freeze
        end
      end
    end
  end
end

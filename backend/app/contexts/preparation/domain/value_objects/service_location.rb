module Preparation
  module Domain
    module ValueObjects
      class ServiceLocation
        CHANNELS = %w[dine_in takeaway].freeze
        MAX_TABLE_REFERENCE_LENGTH = 32

        attr_reader :channel, :table_reference

        def self.valid?(channel:, table_reference:)
          new(channel: channel, table_reference: table_reference)
          true
        rescue ArgumentError
          false
        end

        def initialize(channel:, table_reference: nil)
          @channel = channel.to_s
          unless CHANNELS.include?(@channel)
            raise ArgumentError, "Preparation service channel is invalid"
          end

          @table_reference = normalize_reference(table_reference)
          if @channel != "dine_in" && @table_reference
            raise ArgumentError, "Only dine-in Preparation may retain a table reference"
          end
          freeze
        end

        private

        def normalize_reference(value)
          return nil if value.nil? || value.to_s.strip.empty?

          reference = value.to_s.unicode_normalize(:nfkc).strip.gsub(/\s+/, " ")
          unless reference.length.between?(1, MAX_TABLE_REFERENCE_LENGTH) &&
              reference.match?(/\A[\p{L}\p{N}][\p{L}\p{N} ._\/-]*\z/u)
            raise ArgumentError, "Preparation table reference is invalid"
          end

          reference.freeze
        end
      end
    end
  end
end

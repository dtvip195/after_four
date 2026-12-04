module Preparation
  module Application
    module Contracts
      PreparationItemView = Data.define(
        :id, :product_name, :variant_name, :modifier_snapshot, :quantity, :note,
        :status, :started_at, :completed_at, :created_at, :updated_at
      ) do
        def initialize(modifier_snapshot:, **attributes)
          super(modifier_snapshot: deep_copy(modifier_snapshot), **attributes)
        end

        private

        def deep_copy(value)
          case value
          when Hash
            value.each_with_object({}) do |(key, item), copy|
              copy[key.to_s.freeze] = deep_copy(item)
            end.freeze
          when Array
            value.map { |item| deep_copy(item) }.freeze
          when String
            value.dup.freeze
          when Integer, Float, TrueClass, FalseClass, NilClass
            value
          else
            raise ArgumentError, "modifier snapshot is invalid"
          end
        end
      end
    end
  end
end

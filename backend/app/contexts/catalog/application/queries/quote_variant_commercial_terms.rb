module Catalog
  module Application
    module Queries
      class QuoteVariantCommercialTerms
        Result = Contracts::CommercialQuoteResult
        Reader = Ports::CommercialTermsReader

        def initialize(reader:, selection_validator: Domain::Services::ModifierSelectionValidator.new)
          @reader = reader
          @selection_validator = selection_validator
        end

        def call(scope:, variant_reference:, selections:, at:)
          return Result.invalid unless valid_input?(scope, variant_reference, selections, at)

          read_result = reader.read(scope:, variant_reference:, at:)
          return Result.inconsistent unless read_result.instance_of?(Reader::Result)
          return Result.not_found if read_result.not_found?
          return Result.inconsistent if read_result.inconsistent?
          return Result.unavailable(read_result.failure_reference) if read_result.unavailable?
          return Result.inconsistent unless read_result.found?

          build_quote(read_result.snapshot, selections, at)
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :reader, :selection_validator

        def valid_input?(scope, variant_reference, selections, at)
          scope.instance_of?(Contracts::CatalogScope) && !scope.branch_id.nil? &&
            variant_reference.instance_of?(Contracts::VariantReference) && at.instance_of?(Time) &&
            selections.is_a?(Hash) && selections.all? do |group_id, option_ids|
              uuid?(group_id) && option_ids.is_a?(Array) && option_ids.all? { |id| uuid?(id) }
            end
        end

        def build_quote(snapshot, selections, at)
          return Result.inconsistent unless valid_snapshot?(snapshot, at)

          sellability = Domain::Services::SellabilityDecision.evaluate(
            category_active: snapshot.category_active,
            product_active: snapshot.product_active,
            variant_active: snapshot.variant_active,
            assigned_to_branch: snapshot.assigned_to_branch,
            branch_available: snapshot.branch_available,
            published_menu: snapshot.published_menu,
            effective_price: !snapshot.price.nil?,
            modifier_configuration_valid: snapshot.modifier_configuration_valid
          )
          selection = selection_validator.call(groups: snapshot.modifier_groups, selections:)
          quote = Contracts::CommercialQuote.new(
            variant_id: snapshot.variant_id,
            branch_id: snapshot.branch_id,
            category_id: snapshot.category_id,
            category_name: snapshot.category_name,
            product_id: snapshot.product_id,
            product_name: snapshot.product_name,
            variant_name: snapshot.variant_name,
            sellable: sellability.sellable?,
            accepted: sellability.sellable? && selection.valid?,
            rejection_reasons: sellability.reasons,
            price: snapshot.price,
            modifier_groups: snapshot.modifier_groups,
            selections_valid: selection.valid?,
            selection_reasons: selection.reasons,
            menu_revision: snapshot.menu_revision,
            evaluated_at: at
          )
          Result.found(quote)
        end

        def valid_snapshot?(snapshot, at)
          snapshot.instance_of?(Contracts::CommercialTermsSnapshot) &&
            snapshot.branch_id.is_a?(String) && snapshot.variant_id.is_a?(String) &&
            snapshot.modifier_groups.all? { |group| group.instance_of?(Contracts::CommercialModifierGroup) } &&
            snapshot.price.nil? || (
              snapshot.price.instance_of?(Contracts::EffectiveVariantPrice) &&
              snapshot.price.resolved_at == at && snapshot.price.variant_id == snapshot.variant_id &&
              snapshot.price.branch_id == snapshot.branch_id
            )
        end

        def uuid?(value)
          value.is_a?(String) && Contracts::BrandReference::UUID_PATTERN.match?(value)
        end
      end
    end
  end
end

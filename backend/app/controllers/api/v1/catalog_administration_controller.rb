require "time"

module Api
  module V1
    class CatalogAdministrationController < BaseController
      include IdentitySessionAuthentication
      include CatalogAdministrationAuthorization

      MUTATION_ACTIONS = %i[
        create_category update_category transition_category
        create_product update_product
        create_variant update_variant transition_variant
        create_modifier_group update_modifier_group transition_modifier_group
        create_modifier_option update_modifier_option transition_modifier_option
        upsert_modifier_application create_price update_price submit_price publish_price
        cancel_price
        upsert_assortment publish_menu
      ].freeze

      before_action :authenticate_identity_session!
      before_action :require_same_origin!, only: MUTATION_ACTIONS
      before_action :verify_identity_csrf!, only: MUTATION_ACTIONS

      rescue_from Catalog::Application::Errors::ResourceNotFound, with: :render_resource_not_found
      rescue_from Catalog::Application::Errors::UnauthorizedAdministration, with: :render_forbidden
      rescue_from Catalog::Application::Errors::ValidationFailed, with: :render_validation_failed
      rescue_from Catalog::Application::Errors::StaleRecord, with: :render_stale_record
      rescue_from Catalog::Application::Errors::Conflict, with: :render_conflict
      rescue_from Catalog::Application::Errors::PolicyDecisionRequired, with: :render_policy_decision_required
      rescue_from Catalog::Application::Errors::RuntimeSecurityControlFailure, with: :render_internal_error
      rescue_from Catalog::Application::Errors::AuthorizationDependencyUnavailable, with: :render_service_unavailable
      rescue_from Platform::AuditEvidence::Application::Errors::EventNotApproved,
        Platform::AuditEvidence::Application::Errors::SecurityControlFailure,
        Platform::AuditEvidence::Application::Errors::StorageUnavailable,
        Platform::AuditEvidence::Application::Errors::ConflictingReplay,
        with: :render_internal_error

      def index
        return unless authorize_catalog_administration!(operation: :catalog_read)

        scope = catalog_scope
        snapshot = CatalogCommercialComposition.read(
          identity_authorization: current_catalog_identity_authorization,
          scope:
        )
        render_api_success(
          data: {
            type: "catalog_administration",
            id: scope.brand_id,
            attributes: snapshot.merge(
              brand_id: scope.brand_id,
              branch_id: scope.branch_id,
              policy_gates: {
                price_publication: "owner_decision_required",
                price_publication_decision: "CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY"
              }
            )
          }
        )
      end

      def create_category
        mutate(:category_create, attributes: category_attributes(required: true), status: :created)
      end

      def update_category
        mutate(:category_update, id: params[:id], attributes: category_attributes, expected_version: expected_version)
      end

      def transition_category
        mutate(:category_transition, id: params[:id], **transition_attributes, expected_version: expected_version)
      end

      def create_product
        mutate(:product_create, attributes: product_attributes(required: true), status: :created)
      end

      def update_product
        mutate(:product_update, id: params[:id], attributes: product_attributes, expected_version: expected_version)
      end

      def create_variant
        mutate(:variant_create, attributes: variant_attributes(required: true), status: :created)
      end

      def update_variant
        mutate(:variant_update, id: params[:id], attributes: variant_attributes, expected_version: expected_version)
      end

      def transition_variant
        mutate(:variant_transition, id: params[:id], **transition_attributes, expected_version: expected_version)
      end

      def create_modifier_group
        mutate(:modifier_group_create, attributes: modifier_group_attributes(required: true), status: :created)
      end

      def update_modifier_group
        mutate(:modifier_group_update, id: params[:id], attributes: modifier_group_attributes, expected_version: expected_version)
      end

      def transition_modifier_group
        mutate(:modifier_group_transition, id: params[:id], **transition_attributes, expected_version: expected_version)
      end

      def create_modifier_option
        mutate(:modifier_option_create, attributes: modifier_option_attributes(required: true), status: :created)
      end

      def update_modifier_option
        mutate(:modifier_option_update, id: params[:id], attributes: modifier_option_attributes, expected_version: expected_version)
      end

      def transition_modifier_option
        mutate(:modifier_option_transition, id: params[:id], **transition_attributes, expected_version: expected_version)
      end

      def upsert_modifier_application
        mutate(:modifier_application_upsert, attributes: modifier_application_attributes)
      end

      def create_price
        attributes = price_attributes(required: true).merge(
          creation_request_id: idempotency_key
        )
        mutate(:price_create, attributes:, status: :created)
      end

      def update_price
        mutate(:price_update, id: params[:id], attributes: price_attributes, expected_version: expected_version)
      end

      def submit_price
        mutate(:price_submit, id: params[:id], expected_version: expected_version)
      end

      def publish_price
        mutate(:price_publish, id: params[:id], expected_version: expected_version)
      end

      def cancel_price
        return unless authorize_catalog_administration!(operation: :price_cancel)

        attributes = permitted_attributes([ :reason ], required: true)
        result = CatalogCommercialComposition.cancel_price(
          context: current_authorization_context,
          brand_id: params[:brand_id],
          branch_id: catalog_effective_branch_id,
          arguments: {
            id: params[:id],
            reason: attributes.fetch(:reason),
            expected_version: expected_version
          },
          session_secret: identity_session_database_secret,
          correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
            catalog_correlation_reference
          )
        )
        render_mutation_result(result)
      end

      def upsert_assortment
        mutate(
          :assortment_upsert,
          attributes: assortment_attributes.merge(expected_version: optional_expected_version)
        )
      end

      def publish_menu
        mutate(:menu_publish, expected_version: optional_expected_version)
      end

      private

      def mutate(operation, status: :ok, **arguments)
        return unless authorize_catalog_administration!(operation:)

        result = CatalogCommercialComposition.execute(
          identity_authorization: current_catalog_identity_authorization,
          operation:,
          scope: catalog_scope,
          arguments:,
          session_secret: identity_session_database_secret
        )
        render_mutation_result(result, status:)
      end

      def render_mutation_result(result, status: :ok)
        version = result.change.record[:lock_version]
        response.set_header("ETag", %Q("v#{version}")) if version.is_a?(Integer)
        response.set_header(
          "Idempotent-Replayed",
          (result.audit_receipt.disposition == :matched_existing_in_current_snapshot).to_s
        )
        render_api_success(
          data: {
            type: result.change.target_type,
            id: result.change.target_id,
            version:,
            attributes: result.change.record
          },
          meta: { audit_event_id: result.audit_receipt.event_id },
          status:
        )
      end

      def identity_session_database_secret
        super
      rescue ArgumentError
        raise Catalog::Application::Errors::UnauthorizedAdministration
      end

      def catalog_scope
        CatalogCommercialComposition.scope_for(
          identity_authorization: current_catalog_identity_authorization,
          brand_id: params[:brand_id],
          branch_id: catalog_effective_branch_id
        )
      end

      def catalog_effective_branch_id
        return params[:branch_id] if params[:branch_id].present?

        return current_authorization_context.selected_branch_id if owner_operational_session?

        current_authorization_context.branch_id
      end

      def category_attributes(required: false)
        permitted_attributes(%i[code name position], required:).tap do |value|
          value[:position] = strict_integer(value[:position]) if value.key?(:position)
        end
      end

      def product_attributes(required: false)
        permitted_attributes(%i[category_id code name description], required:)
      end

      def variant_attributes(required: false)
        permitted_attributes(%i[product_id code name position customer_visible], required:).tap do |value|
          value[:position] = strict_integer(value[:position]) if value.key?(:position)
          value[:customer_visible] = strict_boolean(value[:customer_visible]) if value.key?(:customer_visible)
        end
      end

      def modifier_group_attributes(required: false)
        permitted_attributes(
          %i[code name minimum_selections maximum_selections position],
          required:
        ).tap do |value|
          %i[minimum_selections maximum_selections position].each do |key|
            value[key] = strict_integer(value[key]) if value.key?(key)
          end
        end
      end

      def modifier_option_attributes(required: false)
        permitted_attributes(%i[modifier_group_id code name position], required:).tap do |value|
          value[:position] = strict_integer(value[:position]) if value.key?(:position)
        end
      end

      def modifier_application_attributes
        permitted_attributes(
          %i[modifier_group_id product_id variant_id enabled position],
          required: true
        ).tap do |value|
          value[:enabled] = strict_boolean(value[:enabled]) if value.key?(:enabled)
          value[:position] = strict_integer(value[:position]) if value.key?(:position)
        end
      end

      def price_attributes(required: false)
        permitted_attributes(
          %i[variant_id amount_minor effective_from effective_until],
          required:
        ).tap do |value|
          value[:amount_minor] = strict_amount_minor(value[:amount_minor]) if value.key?(:amount_minor)
          value[:effective_from] = strict_time(value[:effective_from]) if value.key?(:effective_from)
          value[:effective_until] = strict_time(value[:effective_until]) if value[:effective_until].present?
        end
      end

      def assortment_attributes
        permitted_attributes(%i[variant_id included available position], required: true).tap do |value|
          value[:included] = strict_boolean(value[:included]) if value.key?(:included)
          value[:available] = strict_boolean(value[:available]) if value.key?(:available)
          value[:position] = strict_integer(value[:position]) if value.key?(:position)
        end
      end

      def transition_attributes
        permitted = permitted_attributes(%i[action reason], required: true)
        { action: permitted.fetch(:action).to_sym, reason: permitted[:reason] }
      end

      def permitted_attributes(keys, required:)
        value = params[:data]
        raise Catalog::Application::Errors::ValidationFailed, { data: [ "is required" ] } if required && !value.is_a?(ActionController::Parameters)
        return {} unless value.is_a?(ActionController::Parameters)
        unless (value.keys.map(&:to_sym) - keys).empty?
          raise Catalog::Application::Errors::ValidationFailed, { data: [ "contains unsupported fields" ] }
        end

        value.permit(*keys).to_h.symbolize_keys
      end

      def expected_version
        value = optional_expected_version
        return value unless value.nil?

        raise Catalog::Application::Errors::ValidationFailed, { if_match: [ "is required" ] }
      end

      def optional_expected_version
        raw = request.headers["If-Match"]
        return if raw.blank?

        match = raw.match(/\A"v(0|[1-9]\d*)"\z/)
        return match[1].to_i if match

        raise Catalog::Application::Errors::ValidationFailed, { if_match: [ "is invalid" ] }
      end

      def idempotency_key
        value = request.headers["Idempotency-Key"]
        unless value.is_a?(String) && value.length.between?(16, 200) && value.match?(/\A[\x21-\x7E]+\z/)
          raise Catalog::Application::Errors::ValidationFailed,
            { idempotency_key: [ "must be an opaque 16–200 character key" ] }
        end
        value
      end

      def strict_integer(value)
        parsed = Integer(value, exception: false)
        return parsed if parsed && parsed.to_s == value.to_s

        raise Catalog::Application::Errors::ValidationFailed, { value: [ "must be an integer" ] }
      end

      def strict_amount_minor(value)
        maximum = "9223372036854775807"
        unless value.instance_of?(String) && value.match?(/\A[1-9]\d*\z/) &&
            (value.length < maximum.length || (value.length == maximum.length && value <= maximum))
          raise Catalog::Application::Errors::ValidationFailed,
            { amount_minor: [ "must be a canonical positive decimal string within bigint range" ] }
        end

        value.to_i
      end

      def strict_boolean(value)
        return value if true.equal?(value) || false.equal?(value)

        raise Catalog::Application::Errors::ValidationFailed, { value: [ "must be a boolean" ] }
      end

      def strict_time(value)
        Time.iso8601(value).utc
      rescue ArgumentError, TypeError
        raise Catalog::Application::Errors::ValidationFailed, { value: [ "must be an ISO 8601 timestamp" ] }
      end

      def render_resource_not_found(_error = nil)
        render_api_error(
          code: "resource_not_found",
          message: "Không tìm thấy dữ liệu yêu cầu.",
          status: :not_found
        )
      end

      def render_forbidden(_error = nil)
        render_api_error(
          code: "forbidden",
          message: "Bạn không có quyền thực hiện thao tác này.",
          status: :forbidden
        )
      end

      def render_validation_failed(error)
        render_api_error(
          code: "validation_failed",
          message: "Dữ liệu không hợp lệ.",
          status: :unprocessable_content,
          field_errors: error.details.flat_map do |field, messages|
            Array(messages).map { |message| { field: field.to_s, message: message } }
          end
        )
      end

      def render_stale_record(_error)
        render_api_error(
          code: "stale_record",
          message: "Dữ liệu đã thay đổi. Vui lòng tải lại.",
          status: :conflict
        )
      end

      def render_conflict(_error)
        render_api_error(
          code: "conflict",
          message: "Thao tác xung đột với dữ liệu hiện tại.",
          status: :conflict
        )
      end

      def render_policy_decision_required(error)
        render_api_error(
          code: "policy_decision_required",
          message: "Thao tác đang chờ quyết định của chủ sở hữu.",
          status: :unprocessable_content,
          details: { decision_reference: error.decision_reference }
        )
      end

      def render_service_unavailable(_error = nil)
        render_api_error(
          code: "service_unavailable",
          message: "Dịch vụ tạm thời chưa sẵn sàng.",
          status: :service_unavailable,
          retryable: true
        )
      end

      def render_internal_error(_error = nil)
        render_api_error(
          code: "internal_error",
          message: "Đã xảy ra lỗi hệ thống.",
          status: :internal_server_error
        )
      end
    end
  end
end

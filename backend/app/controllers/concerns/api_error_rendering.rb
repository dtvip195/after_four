module ApiErrorRendering
  ERROR_MESSAGE_DOMAINS = %w[
    common authentication platform_root owner brand branch workforce permissions
    catalog customers notifications pos cashier payments preparation reports files operations
  ].freeze
  FIELD_MESSAGE_CODES = {
    "is required" => "required",
    "can't be blank" => "required",
    "is invalid" => "invalid",
    "must be positive" => "positive",
    "must be an integer" => "integer",
    "must be a boolean" => "boolean",
    "must be an ISO 8601 timestamp" => "iso8601",
    "contains unsupported fields" => "unsupported_fields",
    "has already been taken" => "taken",
    "doesn't match Password" => "confirmation"
  }.freeze

  private

  def render_api_error(code:, message:, status:, retryable: false, details: {}, field_errors: [])
    render json: {
      error: {
        code: code,
        message: localized_api_message(code, message),
        request_id: request.request_id,
        retryable: retryable,
        details: details,
        field_errors: localize_field_errors(field_errors)
      }
    }, status: status
  end

  def localized_api_message(code, _message)
    key = code.to_s.match?(/\A[a-z0-9_]+\z/) ? code : "unknown_error"
    translation_key = ERROR_MESSAGE_DOMAINS
      .map { |domain| "#{domain}.errors.#{key}" }
      .find { |candidate| I18n.exists?(candidate, :vi) }
    I18n.t(translation_key || "common.errors.unknown_error", locale: :vi)
  end

  def localize_field_errors(field_errors)
    Array(field_errors).map do |entry|
      next entry unless entry.respond_to?(:to_h)

      localized = entry.to_h.deep_dup
      message_key = localized.key?(:message) ? :message : "message"
      message = localized[message_key]
      localized[message_key] = localized_field_message(localized, message) if message
      localized
    end
  end

  def localized_field_message(entry, message)
    raw_code = entry[:code] || entry["code"] || FIELD_MESSAGE_CODES[message]
    raw_code = "too_short" if message.to_s.start_with?("is too short")
    code = raw_code.to_s.match?(/\A[a-z0-9_]+\z/) ? raw_code : "invalid"
    I18n.t("validation.errors.#{code}", locale: :vi, default: I18n.t("validation.errors.invalid", locale: :vi))
  end
end

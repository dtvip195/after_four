# frozen_string_literal: true

# The route evidence IDs are shared by the verifier and the request examples.
# Keeping the identifier construction in one small, dependency-free module
# prevents a controller-wide suite name or a file substring from masquerading
# as route evidence.
module ApiAuthorizationRouteEvidence
  SPEC_PATH = "spec/requests/api_authorization_route_evidence_spec.rb".freeze
  GENERIC_IDS = %w[
    policy_action_matrix
    policy_scope_matrix
    unauthenticated_route_matrix
  ].freeze

  module_function

  def identifier(controller_path:, action:, category:)
    "m1.#{controller_path.tr('/', '.')}.#{action}.#{category}"
  end

  def description(controller_path:, action:, category:)
    id = identifier(controller_path:, action:, category:)
    "M1 evidence #{id} [#{controller_path}##{action}]"
  end

  def route_key(controller_path:, action:)
    "#{controller_path}##{action}"
  end

  def validate_route_keys!(declared:, expected:)
    missing = expected - declared
    stale = declared - expected
    return true if missing.empty? && stale.empty?

    raise ArgumentError, "route evidence keys mismatch: missing=#{missing.inspect}; stale=#{stale.inspect}"
  end

  def validate_unique_ids!(ids)
    duplicates = ids.group_by(&:itself).select { |_id, values| values.length > 1 }.keys
    return true if duplicates.empty?

    raise ArgumentError, "duplicate route evidence IDs: #{duplicates.inspect}"
  end

  def validate_specific_example!(id:, example:)
    raise ArgumentError, "route evidence #{id} has a blank example" if example.to_s.empty?
    if GENERIC_IDS.any? { |generic| example.include?(generic) }
      raise ArgumentError, "route evidence #{id} is generic"
    end
    return true if example.include?(id)

    raise ArgumentError, "route evidence #{id} example is not tied to its stable ID"
  end
end

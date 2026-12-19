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

  def validate_route_aliases!(routes)
    aliases = routes.group_by do |route|
      controller = route.defaults[:controller].to_s
      action = route.defaults[:action].to_s
      "#{controller}##{action}"
    end.filter_map do |route_key, matching_routes|
      paths = matching_routes.map { |route| route.path.spec.to_s }.uniq
      [ route_key, paths ] if paths.length > 1
    end.to_h
    return true if aliases.empty?

    raise ArgumentError, "duplicate live route aliases require explicit evidence: #{aliases.inspect}"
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

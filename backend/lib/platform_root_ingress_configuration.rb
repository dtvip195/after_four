# frozen_string_literal: true

module PlatformRootIngressConfiguration
  DEFAULT_DEVELOPMENT_SIGNING_KEY = "development-only-root-ingress-key".freeze

  module_function

  def resolve(environment:, enforced:, signing_key: nil)
    enforced = enforced.to_s
    raise ArgumentError, "PLATFORM_ROOT_MANAGED_DEVICE_ENFORCED must be true or false" unless
      %w[true false].include?(enforced)

    managed_device_enforced = enforced == "true"
    key = if managed_device_enforced
      raise KeyError, "PLATFORM_ROOT_INGRESS_SIGNING_KEY" if signing_key.to_s.empty?

      signing_key
    else
      signing_key || DEFAULT_DEVELOPMENT_SIGNING_KEY
    end

    if managed_device_enforced && key.bytesize < 32
      raise ArgumentError, "PLATFORM_ROOT_INGRESS_SIGNING_KEY must contain at least 32 bytes"
    end

    { signing_key: key.freeze, managed_device_enforced: managed_device_enforced }.freeze
  end
end

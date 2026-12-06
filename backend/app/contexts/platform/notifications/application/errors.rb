module Platform
  module Notifications
    module Application
      module Errors
        InvalidInput = Class.new(StandardError)
        NotFound = Class.new(StandardError)
        AccessDenied = Class.new(StandardError)
        DeliveryUnavailable = Class.new(StandardError)
        ProviderRetryable = Class.new(StandardError)
        ProviderUncertain = Class.new(StandardError)
        ProviderPermanent = Class.new(StandardError)
        InvalidWebhook = Class.new(StandardError)
      end
    end
  end
end

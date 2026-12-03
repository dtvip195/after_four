module Identity
  module Infrastructure
    module Persistence
      class AuthenticationAuthorityConnection < ActiveRecord::Base
        self.abstract_class = true

        if Rails.env.production? && ENV.fetch("AFTER_FOUR_DATABASE_MODE", "runtime") == "runtime"
          establish_connection ENV.fetch("IDENTITY_AUTHENTICATION_DATABASE_URL")
        elsif !Rails.env.production?
          establish_connection Rails.env.to_sym
        end
      end
    end
  end
end

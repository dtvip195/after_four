module Identity
  module Infrastructure
    module Persistence
      class AuthenticationAuthorityConnection < ActiveRecord::Base
        self.abstract_class = true

        unless Rails.env.production?
          establish_connection Rails.env.to_sym
        end
      end
    end
  end
end

Resend.api_key = -> { ENV["RESEND_API_KEY"] }

if Rails.env.production? && ENV.fetch("AFTER_FOUR_DATABASE_MODE", "runtime") == "runtime"
  Rails.application.config.after_initialize do
    Platform::NotificationEmailConfiguration.new.validate!
  end
end

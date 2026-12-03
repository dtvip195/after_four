background_jobs = Platform::BackgroundJobConfiguration.load

if background_jobs.adapter == :sidekiq
  redis_options = {
    url: background_jobs.redis_url,
    network_timeout: 5,
    reconnect_attempts: 1
  }.freeze

  Sidekiq.configure_server do |configuration|
    configuration.redis = redis_options
  end

  Sidekiq.configure_client do |configuration|
    configuration.redis = redis_options
  end
end

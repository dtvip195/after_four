module ConcurrentRequestTestSupport
  def race_json_posts(path:, params:, headers:)
    ready = Queue.new
    start = Queue.new
    workers = headers.map do |request_headers|
      Thread.new do
        integration = ActionDispatch::Integration::Session.new(Rails.application)
        ready << true
        start.pop
        integration.post(path, params:, headers: request_headers, as: :json)
        [ integration.response.status, integration.response.parsed_body ]
      ensure
        ActiveRecord::Base.connection_pool.release_connection
      end
    end
    workers.length.times { ready.pop }
    workers.length.times { start << true }
    workers.map(&:value)
  ensure
    workers&.each { |worker| worker.join(5) }
  end

  def race_json_patches(path:, requests:)
    ready = Queue.new
    start = Queue.new
    workers = requests.map do |request|
      Thread.new do
        integration = ActionDispatch::Integration::Session.new(Rails.application)
        ready << true
        start.pop
        integration.patch(
          path,
          params: request.fetch(:params),
          headers: request.fetch(:headers),
          as: :json
        )
        [ integration.response.status, integration.response.parsed_body ]
      ensure
        ActiveRecord::Base.connection_pool.release_connection
      end
    end
    workers.length.times { ready.pop }
    workers.length.times { start << true }
    workers.map(&:value)
  ensure
    workers&.each { |worker| worker.join(5) }
  end
end

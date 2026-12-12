class PlatformRootBootstrapResumeTerminal
  NonInteractiveError = Class.new(StandardError)
  ConfirmationError = Class.new(StandardError)

  def initialize(input: $stdin, output: $stdout)
    @input = input
    @output = output
  end

  def confirm!(database_name:, root_identity_id:, lifetime_seconds:)
    unless input.tty? && output.tty?
      raise NonInteractiveError,
        "Bootstrap-resume token issuance requires an Owner-operated interactive TTY"
    end

    output.puts "Development Platform Root bootstrap-resume issuance"
    output.puts "Database: #{database_name}"
    output.puts "Root UUID: #{root_identity_id}"
    output.puts "Lifetime: #{lifetime_seconds} seconds"
    output.print "Type #{database_name}/#{root_identity_id} to continue: "
    output.flush
    confirmation = input.gets.to_s.strip
    return if confirmation == "#{database_name}/#{root_identity_id}"

    raise ConfirmationError, "Bootstrap-resume target confirmation did not match"
  end

  def deliver!(token:, expires_at:)
    output.puts "Bootstrap resume token (shown once): #{token}"
    output.puts "Expires at: #{expires_at.utc.iso8601}"
    output.flush
  end

  private

  attr_reader :input, :output
end

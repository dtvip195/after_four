require "rails_helper"

RSpec.describe "Vietnamese user message catalogue" do
  it "covers every stable Domain rule-violation code exposed by HTTP presentation" do
    domain_codes = Rails.root.glob("app/**/*.rb").flat_map do |path|
      path.read.scan(/RuleViolation\.new\(\s*["']([^"']+)/m).flatten
    end
    controller_codes = Rails.root.glob("app/controllers/**/*.rb").flat_map do |path|
      path.read.scan(/\bcode:\s*["']([a-z0-9_]+)["']/).flatten
    end
    codes = (domain_codes + controller_codes).uniq.sort

    domains = ApiErrorRendering::ERROR_MESSAGE_DOMAINS
    missing = codes.reject do |code|
      domains.any? { |domain| I18n.exists?("#{domain}.errors.#{code}", :vi) }
    end
    expect(missing).to be_empty, "Missing Vietnamese API error messages for: #{missing.join(', ')}"
  end

  it "keeps structured notification copy behind I18n keys" do
    files = %w[
      app/composition/platform_notification_publisher.rb
      app/composition/platform_administration_repository.rb
      app/composition/brand_owner_administration_repository.rb
      app/composition/owner_security_notification_relay.rb
      app/composition/workforce_security_notification_relay.rb
      app/contexts/identity/application/use_cases/owner_governance_lifecycle.rb
    ]
    hardcoded = files.flat_map do |relative_path|
      Rails.root.join(relative_path).read.lines.filter_map.with_index(1) do |line, number|
        match = line.match(/\b(?:title|body):\s*"([^"]+)"/)
        next unless match

        "#{relative_path}:#{number}: #{match[1]}"
      end
    end

    expect(hardcoded).to be_empty,
      "Structured notification messages must resolve through I18n:\n#{hardcoded.join("\n")}"
  end
end

require "rails_helper"

RSpec.describe "JSON dependency decision" do
  it "keeps JSON transitive while preserving standard and Rails serialization" do
    gemfile = Rails.root.join("Gemfile").read
    payload = { "event" => "platform_probe", "sequence" => 1, "accepted" => false }

    expect(gemfile).not_to match(/^gem ["']json["']/)
    expect(JSON.parse(JSON.generate(payload))).to eq(payload)
    expect(ActiveSupport::JSON.decode(ActiveSupport::JSON.encode(payload))).to eq(payload)
    expect(Gem.loaded_specs.fetch("json").version).to be >= Gem::Version.new("3.1.0")
  end
end

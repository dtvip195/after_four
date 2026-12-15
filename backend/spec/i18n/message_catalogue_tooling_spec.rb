require "rails_helper"
require "open3"

RSpec.describe "Vietnamese message catalogue tooling" do
  let(:script) { Rails.root.join("script/message_catalogues") }

  it "validates the canonical YAML catalogue and generated TypeScript resource" do
    stdout, stderr, status = Open3.capture3(script.to_s, "verify", chdir: Rails.root.to_s)

    expect(status).to be_success, [ stdout, stderr ].reject(&:empty?).join("\n")
    expect(stdout).to include("Vietnamese message catalogue is valid and current")
  end

  it "generates the shared resource deterministically" do
    repository_root = Pathname(ENV.fetch("AFTER_FOUR_REPOSITORY_ROOT", Rails.root.join("..").to_s))
    generated = repository_root.join("packages/contracts/src/generated/messages.vi.ts")
    original = generated.read(encoding: Encoding::UTF_8)

    first, first_stderr, first_status = Open3.capture3(script.to_s, "render", chdir: Rails.root.to_s)
    second, second_stderr, second_status = Open3.capture3(script.to_s, "render", chdir: Rails.root.to_s)

    expect(first_status).to be_success, first_stderr
    expect(second_status).to be_success, second_stderr
    expect(first).to eq(second)
    expect(first).to eq(original)
  end
end

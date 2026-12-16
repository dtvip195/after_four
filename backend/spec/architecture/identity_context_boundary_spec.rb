require "spec_helper"

RSpec.describe "Identity context boundary" do
  it "does not depend on Brand Management Infrastructure" do
    identity_root = File.expand_path("../../app/contexts/identity", __dir__)
    violations = Dir.glob(File.join(identity_root, "**/*.rb")).flat_map do |path|
      File.readlines(path).filter_map.with_index(1) do |line, line_number|
        next unless line.include?("BrandManagement::Infrastructure")

        "#{path.delete_prefix("#{identity_root}/")}:#{line_number}:#{line.strip}"
      end
    end

    expect(violations).to be_empty,
      "Identity → Brand Management Infrastructure violations:\n#{violations.join("\n")}"
  end
end

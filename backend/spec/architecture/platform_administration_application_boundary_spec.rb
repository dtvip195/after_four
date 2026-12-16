require "spec_helper"

RSpec.describe "Platform Administration Application boundary" do
  it "does not read framework configuration, process environment, or composition roots" do
    application_root = File.expand_path(
      "../../app/contexts/platform/administration/application",
      __dir__
    )
    violations = Dir.glob(File.join(application_root, "**/*.rb")).flat_map do |path|
      File.readlines(path).filter_map.with_index(1) do |line, line_number|
        next unless line.match?(/Rails\.|\bENV(?:\[|\.fetch)|\b[A-Z][A-Za-z0-9]*Composition\b/)

        "#{path.delete_prefix("#{application_root}/")}:#{line_number}:#{line.strip}"
      end
    end

    expect(violations).to be_empty,
      "Platform Administration Application boundary violations:\n#{violations.join("\n")}"
  end
end

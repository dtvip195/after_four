require "rails_helper"
require "stringio"

RSpec.describe PlatformRootBootstrapResumeTerminal do
  class TtyStringIO < StringIO
    def tty?
      true
    end
  end

  it "requires an interactive input and output before permitting issuance" do
    terminal = described_class.new(input: StringIO.new, output: StringIO.new)

    expect do
      terminal.confirm!(
        database_name: "after_four_development",
        root_identity_id: "root-id",
        lifetime_seconds: 900
      )
    end.to raise_error(described_class::NonInteractiveError)
  end

  it "requires an exact target confirmation and prints the raw token exactly once" do
    input = TtyStringIO.new("after_four_development/root-id\n")
    output = TtyStringIO.new
    terminal = described_class.new(input:, output:)

    terminal.confirm!(
      database_name: "after_four_development",
      root_identity_id: "root-id",
      lifetime_seconds: 900
    )
    terminal.deliver!(token: "one-time-secret", expires_at: Time.utc(2026, 12, 7, 4))

    expect(output.string.scan("one-time-secret").length).to eq(1)
    expect(output.string).to include(
      "Database: after_four_development",
      "Root UUID: root-id",
      "Lifetime: 900 seconds",
      "Expires at: 2026-12-07T04:00:00Z"
    )
  end

  it "rejects a mistyped target confirmation before delivery" do
    terminal = described_class.new(
      input: TtyStringIO.new("after_four_development/wrong-root\n"),
      output: TtyStringIO.new
    )

    expect do
      terminal.confirm!(
        database_name: "after_four_development",
        root_identity_id: "root-id",
        lifetime_seconds: 900
      )
    end.to raise_error(described_class::ConfirmationError)
  end
end

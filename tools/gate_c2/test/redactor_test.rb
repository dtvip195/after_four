# frozen_string_literal: true

require_relative "test_helper"

class RedactorTest < Minitest::Test
  def test_redacts_exact_secrets_and_credential_patterns
    redactor = AfterFour::GateC2::Redactor.new(["synthetic-secret-value"])
    output = redactor.redact("password=visible synthetic-secret-value postgresql://user:pass@host/db")

    refute_includes output, "visible"
    refute_includes output, "synthetic-secret-value"
    refute_includes output, "user:pass"
    assert redactor.secret_present?("token=visible")
  end
end

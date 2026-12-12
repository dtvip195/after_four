require "json"
require "time"

class DailyClosingSourceProjectionAdapter
  include Reporting::Application::Ports::DailyClosingSourceProjection

  PROJECTION_SQL = <<~SQL.freeze
    SELECT public.reporting_daily_close_projection(
      $1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid,
      $7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz,
      $13::integer, $14::date, $15::timestamptz
    )::text
  SQL

  def call(authorization:, session_secret:, cutoff_minutes:, operating_day:, source_cutoff:)
    unless Reporting::Application::Contracts::DailyClosingAuthorization.trusted?(authorization) &&
        session_secret.is_a?(String) && !session_secret.empty?
      raise Reporting::Domain::Errors::RuleViolation.new(
        "forbidden", "Daily Closing source projection is not authorized"
      )
    end

    raw = ActiveRecord::Base.connection.raw_connection.exec_params(
      PROJECTION_SQL,
      [
        session_secret, authorization.actor_id, authorization.organization_id,
        authorization.branch_id, authorization.session_id, authorization.correlation_id,
        authorization.capability, authorization.authority_kind.to_s,
        authorization.role_assignment_reference, authorization.employee_reference,
        authorization.assurance_reference, authorization.authorized_at.iso8601(6),
        cutoff_minutes, operating_day.iso8601, source_cutoff.iso8601(6)
      ]
    ).getvalue(0, 0)
    JSON.parse(raw)
  rescue PG::Error => error
    message = error.result&.error_field(PG::Result::PG_DIAG_MESSAGE_PRIMARY)
    code, public_message = case message
    when "One exact Daily Closing Branch scope is required"
      [ "resource_not_found", "Daily Closing Branch was not found" ]
    when "Daily Closing source cutoff is invalid"
      [ "daily_closing_day_invalid", "Daily Closing source cutoff is invalid" ]
    when "Daily Closing cutoff configuration is invalid"
      [ "daily_closing_configuration_invalid", "Daily Closing configuration is invalid" ]
    else
      [ "forbidden", "Daily Closing source projection was rejected" ]
    end
    raise Reporting::Domain::Errors::RuleViolation.new(code, public_message), cause: error
  rescue JSON::ParserError, TypeError
    raise Reporting::Domain::Errors::RuleViolation.new(
      "daily_closing_source_invalid", "Daily Closing source projection is invalid"
    )
  end
end

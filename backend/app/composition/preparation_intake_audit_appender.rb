class PreparationIntakeAuditAppender < Platform::AuditEvidence::Infrastructure::PostgresqlAppender
  SQL = <<~SQL.freeze
    SELECT * FROM public.preparation_append_intake_audit(
      $1::uuid, $2::uuid, $3::uuid, $4::uuid, $5::varchar, $6::varchar,
      $7::varchar, $8::varchar, $9::smallint, $10::timestamptz, $11::varchar,
      $12::smallint, $13::uuid, $14::uuid, $15::uuid, $16::varchar, $17::uuid,
      $18::varchar, $19::jsonb
    )
  SQL

  def initialize(transition_context:, **dependencies)
    @transition_context = transition_context
    super(**dependencies)
  end

  private

  attr_reader :transition_context

  def append_call(event_id:, registration:, request:)
    unless request.actor_evidence.is_a?(
      Platform::AuditEvidence::Domain::SystemActorEvidence
    )
      raise Platform::AuditEvidence::Application::Errors::SecurityControlFailure
    end

    [
      SQL,
      [ transition_context ] + system_parameters(event_id:, registration:, request:)
    ]
  end
end

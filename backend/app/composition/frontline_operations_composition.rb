module FrontlineOperationsComposition
  module_function

  def availability_repository
    Catalog::Infrastructure::Persistence::ActiveRecordBranchAvailabilityRepository.new
  end

  def change_branch_availability(
    business_authorization:, session_secret:, variant_id:, available:, reason:,
    expected_restored_at:, expected_version:, idempotency_key:, clock: -> { Time.current }
  )
    adapter = CatalogAvailabilityAuthorizationAdapter.new
    authorization = adapter.availability_context(business_authorization: business_authorization)
    use_case = Catalog::Application::UseCases::ChangeBranchAvailability.new(
      repository: availability_repository,
      executor: lambda do |session_secret:, attributes:, **|
        CatalogCommercialComposition.execute_availability(
          business_authorization: business_authorization,
          attributes: attributes,
          session_secret: session_secret
        )
      end,
      id_generator: -> { SecureRandom.uuid },
      clock: clock
    )
    use_case.call(
      authorization: authorization,
      session_secret: session_secret,
      variant_id: variant_id,
      available: available,
      reason: reason,
      expected_restored_at: expected_restored_at,
      expected_version: expected_version,
      idempotency_key: idempotency_key
    )
  end

  def handoff_repository
    Preparation::Infrastructure::Persistence::ActiveRecordHandoffRepository.new
  end

  def mark_handoff_ready_use_case(clock: -> { Time.current })
    Preparation::Application::UseCases::MarkHandoffReady.new(
      repository: handoff_repository,
      id_generator: -> { SecureRandom.uuid },
      clock: clock
    )
  end

  def complete_handoff_use_case(clock: -> { Time.current })
    Preparation::Application::UseCases::CompleteHandoff.new(
      repository: handoff_repository,
      clock: clock
    )
  end

  def report_handoff_issue_use_case(clock: -> { Time.current })
    Preparation::Application::UseCases::ReportHandoffIssue.new(
      repository: handoff_repository,
      clock: clock
    )
  end

  def print_job_repository
    Operations::Infrastructure::Persistence::ActiveRecordPrintJobRepository.new
  end

  def printable_document_source = FrontlinePrintableDocumentSourceAdapter.new

  def visible_print_jobs(brand_id:, branch_id:, read_scope:, limit: 50)
    print_job_repository.list(brand_id:, branch_id:, limit:).select do |snapshot|
      source_visible?(
        source_kind: snapshot.source_kind,
        source_id: snapshot.source_id,
        branch_id:,
        read_scope:
      )
    end
  end

  def source_visible?(source_kind:, source_id:, branch_id:, read_scope:)
    printable_document_source.fetch(source_kind:, source_id:, branch_id:, read_scope:)
    true
  rescue Operations::Application::Ports::PrintableDocumentSource::NotPrintable
    true
  rescue Operations::Application::Ports::PrintableDocumentSource::NotFound
    false
  end

  def create_print_job_use_case(clock: -> { Time.current })
    Operations::Application::UseCases::CreatePrintJob.new(
      repository: print_job_repository,
      source: printable_document_source,
      id_generator: -> { SecureRandom.uuid },
      clock: clock
    )
  end

  def record_print_event_use_case(clock: -> { Time.current })
    Operations::Application::UseCases::RecordPrintEvent.new(
      repository: print_job_repository,
      clock: clock
    )
  end
end

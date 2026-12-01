module AuditEvidenceComposition
  module_function

  def create_employee_use_case
    CreateAuditedEmployee.new
  end

  def event_reader
    Platform::AuditEvidence::Infrastructure::PostgresqlEventReader.new
  end

  def read_use_case
    Platform::AuditEvidence::Application::ReadOrganizationEvents.new(reader: event_reader)
  end

  def export_use_case
    Platform::AuditEvidence::Application::BuildOrganizationExport.new(reader: event_reader)
  end

  def integrity_manifest_use_case
    Platform::AuditEvidence::Application::BuildIntegrityManifest.new(reader: event_reader)
  end
end

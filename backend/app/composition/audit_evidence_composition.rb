module AuditEvidenceComposition
  module_function

  def create_employee_use_case
    CreateAuditedEmployee.new
  end

  def read_use_case(reader:)
    Platform::AuditEvidence::Application::ReadOrganizationEvents.new(reader: validated_reader(reader))
  end

  def export_use_case(reader:)
    Platform::AuditEvidence::Application::BuildOrganizationExport.new(reader: validated_reader(reader))
  end

  def integrity_manifest_use_case(reader:)
    Platform::AuditEvidence::Application::BuildIntegrityManifest.new(reader: validated_reader(reader))
  end

  def validated_reader(reader)
    unless reader.is_a?(Platform::AuditEvidence::Application::Ports::EventReader)
      raise ArgumentError, "Audit reads require an explicit EventReader backed by the dedicated reader identity"
    end

    reader
  end
end

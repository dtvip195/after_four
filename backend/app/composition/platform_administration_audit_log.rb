class PlatformAdministrationAuditLog
  include Identity::Application::Ports::PlatformSecurityAuditLog

  def initialize(audit_trail: PlatformAdministrationPersistenceComposition.audit_trail)
    @audit_trail = audit_trail
  end

  def append!(event)
    audit_trail.append(attributes: event)
  end


  private

  attr_reader :audit_trail
end

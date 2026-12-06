module WorkforceAccessInvitationComposition
  module_function

  def accept_use_case
    Workforce::Application::UseCases::AcceptAccessInvitation.new(
      acceptance: WorkforceAccessInvitationAcceptance.new
    )
  end
end

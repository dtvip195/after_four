class OwnerBranchContextDirectoryAdapter
  include Identity::Application::Ports::OwnerBranchContextDirectory

  MAX_BRANCHES = 500

  def initialize(
    directory: BrandManagement::Infrastructure::Persistence::ActiveRecordAccessControlDirectory.new
  )
    @directory = directory
  end

  def active_for(brand_id:)
    return unless Identity::Application::Contracts::SafeFailureReference.valid_value?(brand_id)

    rows = directory.branches(brand_id:)
      .select { |branch| branch.fetch(:status) == "active" }
    return if rows.length > MAX_BRANCHES

    rows.map do |branch|
      {
        id: branch.fetch(:id),
        name: branch.fetch(:name),
        timezone_name: branch.fetch(:timezone_name)
      }.freeze
    end.freeze
  end

  private

  attr_reader :directory
end

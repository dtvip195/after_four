module Api
  module V1
    class BranchCommercialMenuPresenter
      def self.render(page:, branch_id:)
        {
          type: "branch_commercial_menu",
          id: branch_id,
          attributes: {
            branch_id:,
            items: page.quotes.map { |quote| CommercialQuotePresenter.render(quote).fetch(:attributes) }
          }
        }
      end
    end
  end
end

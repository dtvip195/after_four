module Api
  module V1
    class BankTransferInstructionsPresenter
      class << self
        def render(instructions)
          {
            type: "bank_transfer_instructions",
            id: instructions.order_id,
            attributes: {
              state: instructions.state,
              order_id: instructions.order_id,
              order_number: instructions.order_number,
              amount: {
                amount: instructions.amount.to_s,
                currency: instructions.currency_code
              },
              transfer_reference: instructions.transfer_reference,
              beneficiary: render_beneficiary(instructions.beneficiary),
              qr: instructions.beneficiary&.qr_payload
            }
          }
        end

        private

        def render_beneficiary(beneficiary)
          return if beneficiary.nil?

          {
            bank_name: beneficiary.bank_name,
            account_holder: beneficiary.account_holder,
            account_number: beneficiary.account_number
          }
        end
      end
    end
  end
end

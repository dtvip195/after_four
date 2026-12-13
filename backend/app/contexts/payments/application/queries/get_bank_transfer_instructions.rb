module Payments
  module Application
    module Queries
      class GetBankTransferInstructions
        Contracts = Application::Contracts
        OrderPort = Application::Ports::BankTransferOrderReader
        ConfigurationPort = Application::Ports::BankTransferBeneficiaryConfiguration
        Result = Contracts::GetBankTransferInstructionsResult
        ORDER_STATES = %w[draft confirmed held expired cancelled closed].freeze
        INSTRUCTION_ELIGIBLE_STATES = %w[confirmed held].freeze

        def initialize(order_reader:, payment_status_query:, beneficiary_configuration:)
          @order_reader = order_reader
          @payment_status_query = payment_status_query
          @beneficiary_configuration = beneficiary_configuration
        end

        def call(branch_reference:, order_reference:)
          return Result.invalid unless branch_reference.instance_of?(Contracts::BranchReference)
          return Result.invalid unless order_reference.instance_of?(Contracts::OrderReference)

          order_result = order_reader.find(
            branch_reference: branch_reference,
            order_reference: order_reference
          )
          fact = map_order(order_result, branch_reference, order_reference)
          return fact unless fact.is_a?(OrderPort::Fact)

          payment_result = payment_status_query.call(
            branch_reference: branch_reference,
            order_reference: order_reference
          )
          payment = map_payment(payment_result, fact)
          return payment unless payment.is_a?(Contracts::PaymentStatusView)
          return found_instructions(fact, payment, "payment_already_settled") unless payment.funding_status == "unpaid"
          unless INSTRUCTION_ELIGIBLE_STATES.include?(fact.status)
            return found_instructions(fact, payment, "order_not_eligible")
          end

          configuration_result = beneficiary_configuration.fetch(branch_reference: branch_reference)
          return Result.inconsistent unless configuration_result.is_a?(ConfigurationPort::Result)
          return found_instructions(fact, payment, "configuration_required") if configuration_result.unconfigured?
          return Result.inconsistent if configuration_result.invalid?
          return Result.inconsistent unless configuration_result.configured?
          return Result.inconsistent unless valid_configuration?(configuration_result.configuration)

          found_instructions(fact, payment, "ready", configuration_result.configuration)
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :order_reader, :payment_status_query, :beneficiary_configuration

        def map_order(result, branch_reference, order_reference)
          return Result.inconsistent unless result.is_a?(OrderPort::Result)
          return Result.not_found if result.not_found?
          return Result.inconsistent if result.inconsistent?
          return unavailable(result.failure_reference) if result.unavailable?
          return Result.inconsistent unless result.found?
          return Result.inconsistent unless valid_order?(result.fact, branch_reference, order_reference)

          result.fact
        end

        def map_payment(result, order_fact)
          return Result.inconsistent unless result.is_a?(Contracts::GetPaymentStatusResult)
          return Result.not_found if result.not_found? || result.invalid?
          return Result.inconsistent if result.inconsistent?
          return unavailable(result.failure_reference) if result.unavailable?
          return Result.inconsistent unless result.found?
          return Result.inconsistent unless result.payment.instance_of?(Contracts::PaymentStatusView)
          return Result.inconsistent unless result.payment.order_id == order_fact.id
          return Result.inconsistent unless result.payment.target_amount == order_fact.amount
          return Result.inconsistent unless result.payment.currency_code == order_fact.currency_code

          result.payment
        end

        def unavailable(reference)
          return Result.inconsistent unless reference.instance_of?(Contracts::SafeFailureReference)

          Result.unavailable(reference)
        end

        def valid_order?(fact, branch_reference, order_reference)
          fact.is_a?(OrderPort::Fact) && fact.id == order_reference.value &&
            fact.branch_id == branch_reference.value && ORDER_STATES.include?(fact.status) &&
            nonempty?(fact.order_number, 100) && fact.amount.is_a?(Integer) && fact.amount.positive? &&
            fact.currency_code.is_a?(String) && fact.currency_code.match?(/\A[A-Z]{3}\z/)
        end

        def valid_configuration?(configuration)
          configuration.is_a?(ConfigurationPort::Configuration) &&
            nonempty?(configuration.bank_name, 160) && nonempty?(configuration.account_holder, 160) &&
            nonempty?(configuration.account_number, 64) &&
            (configuration.qr_payload.nil? || nonempty?(configuration.qr_payload, 512)) &&
            configuration.configuration_version.is_a?(Integer) &&
            configuration.configuration_version.positive? &&
            configuration.configuration_digest.to_s.match?(/\A[0-9a-f]{64}\z/)
        end

        def found_instructions(order_fact, payment, state, configuration = nil)
          beneficiary = if configuration
            Contracts::BankTransferBeneficiary.new(
              bank_name: configuration.bank_name,
              account_holder: configuration.account_holder,
              account_number: configuration.account_number,
              qr_payload: configuration.qr_payload
            )
          end
          Result.found(
            Contracts::BankTransferInstructions.new(
              state: state,
              branch_id: order_fact.branch_id,
              order_id: order_fact.id,
              order_number: order_fact.order_number,
              amount: payment.target_amount,
              currency_code: payment.currency_code,
              transfer_reference: order_fact.order_number,
              beneficiary: beneficiary
            )
          )
        end

        def nonempty?(value, maximum)
          value.is_a?(String) && value.length.between?(1, maximum) && value == value.strip &&
            !value.match?(/[[:cntrl:]]/)
        end
      end
    end
  end
end

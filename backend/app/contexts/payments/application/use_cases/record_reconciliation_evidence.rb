require "digest"

module Payments
  module Application
    module UseCases
      class RecordReconciliationEvidence
        def initialize(
          order_gateway:, payment_repository:, reconciliation_repository:, audit_log:,
          unit_of_work:, clock:,
          beneficiary_configuration: Application::Ports::BankTransferBeneficiaryConfiguration
        )
          @order_gateway = order_gateway
          @payment_repository = payment_repository
          @reconciliation_repository = reconciliation_repository
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @clock = clock
          @beneficiary_configuration = beneficiary_configuration
        end

        def call(
          source_type:, order_id:, amount:, currency_code:, external_reference:,
          evidence_digest:, observed_at:, idempotency_key:, authorization:,
          session_secret: nil
        )
          validate!(source_type:, amount:, currency_code:, external_reference:, evidence_digest:,
            observed_at:, idempotency_key:, authorization:)
          result = nil
          unit_of_work.call do |transaction|
            order = order_gateway.lock(order_id)
            validate_scope!(order, authorization)
            payment = payment_repository.lock_by_order_id(order.id.to_s)
            reference_digest = Digest::SHA256.hexdigest(external_reference)
            reference_state = reconciliation_repository.reference_state(
              organization_id: authorization.organization_id,
              payment_id: payment.id.to_s,
              external_reference_digest: reference_digest,
              authorization: authorization,
              session_secret: session_secret
            )
            classification = Domain::Policies::ReconciliationPolicy.classify(
              source_type: source_type,
              amount: amount,
              currency_code: currency_code,
              target_amount: payment.target_amount,
              target_currency_code: payment.currency_code,
              duplicate_reference: reference_state.fetch(:duplicate),
              conflicting_reference: reference_state.fetch(:conflicting)
            )
            beneficiary_context = beneficiary_context!(source_type, authorization.branch_id)
            now = clock.call
            result = reconciliation_repository.record_evidence(
              transaction: transaction,
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order.id.to_s,
              payment_id: payment.id.to_s,
              source_type: source_type,
              classification: classification,
              amount: Integer(amount),
              currency_code: currency_code.to_s.upcase,
              external_reference_digest: reference_digest,
              evidence_digest: evidence_digest,
              idempotency_key: idempotency_key,
              actor_id: authorization.actor_id,
              authorization: authorization,
              session_secret: session_secret,
              observed_at: observed_at.to_time.utc,
              beneficiary_configuration_version: beneficiary_context&.configuration_version,
              beneficiary_configuration_digest: beneficiary_context&.configuration_digest,
              now: now
            )
            unless result.replayed || result.audit_recorded
              audit_log.evidence_recorded(
                transaction: transaction,
                reconciliation_case: result.reconciliation_case,
                authorization: authorization,
                idempotency_key: idempotency_key,
                now: now
              )
            end
          end
          result
        rescue Application::Ports::PaymentRepository::NotFound,
          Application::Ports::ReconciliationRepository::NotFound
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Payment evidence target was not found")
        end

        private

        attr_reader :order_gateway, :payment_repository, :reconciliation_repository,
          :audit_log, :unit_of_work, :clock
        attr_reader :beneficiary_configuration

        def beneficiary_context!(source_type, branch_id)
          return unless source_type == "bank_observation"

          result = beneficiary_configuration.fetch(
            branch_reference: Contracts::BranchReference.new(branch_id)
          )
          unless result.is_a?(Application::Ports::BankTransferBeneficiaryConfiguration::Result) &&
              result.configured?
            raise Domain::Errors::RuleViolation.new(
              "bank_transfer_configuration_required",
              "Authorized beneficiary configuration is required before bank observation"
            )
          end
          configuration = result.configuration
          unless configuration.configuration_version.is_a?(Integer) &&
              configuration.configuration_version.positive? &&
              configuration.configuration_digest.to_s.match?(/\A[0-9a-f]{64}\z/)
            raise Domain::Errors::RuleViolation.new(
              "bank_transfer_configuration_invalid",
              "Authorized beneficiary configuration is invalid"
            )
          end

          configuration
        end

        def validate!(
          source_type:, amount:, currency_code:, external_reference:, evidence_digest:,
          observed_at:, idempotency_key:, authorization:
        )
          trusted = Contracts::FinancialOperationAuthorization.trusted?(authorization)
          expected_capability = source_type == "customer_claim" ?
            "pos.payments.evidence.submit" : "pos.payments.bank.observe"
          valid = trusted && authorization.capability == expected_capability &&
            Domain::Policies::ReconciliationPolicy::SOURCES.include?(source_type) &&
            Integer(amount).positive? && currency_code.to_s.match?(/\A[A-Z]{3}\z/) &&
            external_reference.is_a?(String) && external_reference.length.between?(1, 200) &&
            evidence_digest.to_s.match?(/\A[0-9a-f]{64}\z/) &&
            idempotency_key.is_a?(String) && idempotency_key.length.between?(16, 200) &&
            observed_at.respond_to?(:to_time)
          return if valid

          raise Domain::Errors::RuleViolation.new(
            "invalid_payment_evidence", "Payment evidence is invalid"
          )
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new(
            "invalid_payment_evidence", "Payment evidence is invalid"
          )
        end

        def validate_scope!(order, authorization)
          return if order.branch_id == authorization.branch_id

          raise Domain::Errors::RuleViolation.new(
            "resource_not_found", "Payment evidence target was not found"
          )
        end
      end
    end
  end
end

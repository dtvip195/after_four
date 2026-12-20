require "rails_helper"

RSpec.describe Customers::Infrastructure::Persistence::ActiveRecordRepository do
  let(:repository) { described_class.new }
  let(:now) { Time.utc(2026, 12, 14, 0, 0, 0) }

  it "registers an encrypted Customer, rejects duplicate admission and replays the same request" do
    scope = create_scope
    attributes = {
      display_name: "Khách thử nghiệm",
      phone: "098 765 4321",
      email: "CUSTOMER@EXAMPLE.TEST",
      preferred_language: "vi"
    }

    customer, replayed = repository.register(
      **scope, attributes: attributes, idempotency_key: "customer-create-synthetic-001", now: now
    )
    replay, replayed_again = repository.register(
      **scope, attributes: attributes, idempotency_key: "customer-create-synthetic-001", now: now
    )

    record = Customers::Infrastructure::Persistence::CustomerProfileRecord.find(customer.fetch(:id))
    expect([ replayed, replayed_again ]).to eq([ false, true ])
    expect(replay).to eq(customer)
    expect(record.profile_ciphertext).not_to include("Khách thử nghiệm", "0987654321", "customer@example.test")
    expect(record.phone_digest).to match(/\A[0-9a-f]{64}\z/)
    expect(record.phone_last_four).to eq("4321")

    expect do
      repository.register(
        **scope,
        attributes: attributes.merge(display_name: "Hồ sơ trùng"),
        idempotency_key: "customer-create-synthetic-002",
        now: now
      )
    end.to raise_error(Customers::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("customer_phone_unavailable")
    }
  end

  it "changes a phone without releasing the former number and never re-identifies an anonymized profile" do
    scope = create_scope
    customer, = repository.register(
      **scope,
      attributes: { display_name: "Synthetic Customer", phone: "0987654321" },
      idempotency_key: "customer-create-change-001",
      now: now
    )
    order = Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: scope.fetch(:branch_id), created_by_actor_id: scope.fetch(:actor_id),
      customer_profile_id: customer.fetch(:id), order_number: "AF-CUSTOMER-HISTORY",
      channel: "takeaway", status: "draft", total_amount: 0, currency_code: "VND",
      commercial_schema_version: 1, creation_idempotency_key: "customer-history-order",
      creation_request_fingerprint: "a" * 64, created_at: now, updated_at: now
    )
    corrected = repository.correct(
      brand_id: scope.fetch(:brand_id),
      branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id),
      customer_id: customer.fetch(:id),
      attributes: { phone: "0912345678", display_name: "Synthetic Corrected" },
      expected_version: customer.fetch(:version),
      now: now + 1.minute
    )
    old_admission = Customers::Infrastructure::Persistence::CustomerPhoneAdmissionRecord
      .find_by!(admission_state: "restricted")
    expect(old_admission).to have_attributes(customer_profile_id: nil, restriction_reason: "customer_phone_changed")
    expect(corrected).to include(phone: "0912345678", display_name: "Synthetic Corrected")
    expect(corrected.fetch(:id)).to eq(customer.fetch(:id))
    expect(order.reload.customer_profile_id).to eq(customer.fetch(:id))

    privacy_case, = repository.open_privacy_case(
      brand_id: scope.fetch(:brand_id),
      actor_id: scope.fetch(:actor_id),
      customer_id: customer.fetch(:id),
      request_type: "anonymization",
      policy_code: "synthetic-privacy-v1",
      idempotency_key: "synthetic-anonymization-case-001",
      now: now + 2.minutes
    )
    expect do
      repository.anonymize(
        brand_id: scope.fetch(:brand_id), branch_id: scope.fetch(:branch_id),
        actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id),
        privacy_case_id: privacy_case.fetch(:id), expected_version: corrected.fetch(:version),
        now: now + 3.minutes
      )
    end.to raise_error(Customers::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("resource_not_found")
    }
    approved_case = repository.decide_privacy_case(
      brand_id: scope.fetch(:brand_id), branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id),
      case_id: privacy_case.fetch(:id), decision: "approve", verification_state: "verified",
      reason: "Synthetic identity evidence verified", expected_version: privacy_case.fetch(:version),
      now: now + 3.minutes
    )
    anonymized = repository.anonymize(
      brand_id: scope.fetch(:brand_id),
      branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id),
      customer_id: customer.fetch(:id),
      privacy_case_id: approved_case.fetch(:id),
      expected_version: corrected.fetch(:version),
      now: now + 4.minutes
    )
    expect(anonymized).to include(lifecycle_status: "anonymized", phone_masked: nil)
    expect do
      repository.correct(
        brand_id: scope.fetch(:brand_id),
        branch_id: scope.fetch(:branch_id),
        actor_id: scope.fetch(:actor_id),
        customer_id: customer.fetch(:id),
        attributes: { display_name: "Forbidden" },
        expected_version: anonymized.fetch(:version),
        now: now + 5.minutes
      )
    end.to raise_error(Customers::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("customer_anonymized")
    }
  end

  it "rejects approval when a privacy request was not verified" do
    scope = create_scope
    customer, = repository.register(
      **scope,
      attributes: { display_name: "Synthetic Privacy", phone: "0901234567" },
      idempotency_key: "customer-create-privacy-001",
      now: now
    )
    privacy_case, = repository.open_privacy_case(
      brand_id: scope.fetch(:brand_id), actor_id: scope.fetch(:actor_id),
      customer_id: customer.fetch(:id), request_type: "access",
      policy_code: "synthetic-privacy-v1",
      idempotency_key: "synthetic-access-case-001", now: now
    )

    expect do
      repository.decide_privacy_case(
        brand_id: scope.fetch(:brand_id), branch_id: scope.fetch(:branch_id),
        actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id),
        case_id: privacy_case.fetch(:id), decision: "approve", verification_state: "failed",
        reason: "Synthetic evidence did not match", expected_version: privacy_case.fetch(:version),
        now: now + 1.minute
      )
    end.to raise_error(Customers::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("invalid_request")
    }
  end

  it "records affirmative consent and withdrawal as immutable evidence" do
    scope = create_scope
    customer, = repository.register(
      **scope,
      attributes: { display_name: "Synthetic Consent", phone: "0901234567" },
      idempotency_key: "customer-create-consent-001",
      now: now
    )
    grant, replayed = repository.record_consent(
      brand_id: scope.fetch(:brand_id), branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id),
      purpose_code: "marketing_email", decision: "granted", notice_version: "synthetic-v1",
      collection_context: "customer-profile", idempotency_key: "customer-consent-grant-001",
      now: now + 1.minute
    )
    grant_replay, replayed_again = repository.record_consent(
      brand_id: scope.fetch(:brand_id), branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id),
      purpose_code: "marketing_email", decision: "granted", notice_version: "synthetic-v1",
      collection_context: "customer-profile", idempotency_key: "customer-consent-grant-001",
      now: now + 90.seconds
    )
    withdrawal, = repository.record_consent(
      brand_id: scope.fetch(:brand_id), branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id),
      purpose_code: "marketing_email", decision: "withdrawn", notice_version: "synthetic-v1",
      collection_context: "customer-profile", idempotency_key: "customer-consent-withdraw-001",
      now: now + 2.minutes
    )

    expect([ replayed, replayed_again ]).to eq([ false, true ])
    expect(grant_replay).to eq(grant)
    expect([ grant.fetch(:decision), withdrawal.fetch(:decision) ]).to eq(%w[granted withdrawn])
    expect do
      repository.record_consent(
        brand_id: scope.fetch(:brand_id), branch_id: scope.fetch(:branch_id),
        actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id),
        purpose_code: "marketing_email", decision: "withdrawn", notice_version: "synthetic-v1",
        collection_context: "customer-profile", idempotency_key: "customer-consent-grant-001",
        now: now + 3.minutes
      )
    end.to raise_error(Customers::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("idempotency_conflict")
    }
    expect do
      Customers::Infrastructure::Persistence::CustomerConsentEventRecord
        .find(grant.fetch(:id)).update!(decision: "withdrawn")
    end.to raise_error(ActiveRecord::StatementInvalid, /append-only/)
  end

  it "replays only the exact encrypted service note command" do
    scope = create_scope
    customer, = repository.register(
      **scope,
      attributes: { display_name: "Synthetic Note", phone: "0901234567" },
      idempotency_key: "customer-create-note-001",
      now: now
    )
    note, replayed = repository.add_note(
      brand_id: scope.fetch(:brand_id), branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id),
      note: "Cần phục vụ ít đá", idempotency_key: "customer-service-note-001", now: now
    )
    replay, replayed_again = repository.add_note(
      brand_id: scope.fetch(:brand_id), branch_id: scope.fetch(:branch_id),
      actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id),
      note: "Cần phục vụ ít đá", idempotency_key: "customer-service-note-001", now: now + 1.minute
    )

    expect([ replayed, replayed_again ]).to eq([ false, true ])
    expect(replay).to eq(note)
    expect do
      repository.add_note(
        brand_id: scope.fetch(:brand_id), branch_id: scope.fetch(:branch_id),
        actor_id: scope.fetch(:actor_id), customer_id: customer.fetch(:id),
        note: "Different note", idempotency_key: "customer-service-note-001", now: now + 2.minutes
      )
    end.to raise_error(Customers::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("idempotency_conflict")
    }
  end

  private

  def create_scope
    brand = create(:brand_record)
    branch = create(:branch_record, brand: brand)
    actor = create(:identity_user_record, brand_id: brand.id)
    {
      brand_id: brand.id,
      branch_id: branch.id,
      actor_id: actor.id
    }
  end
end

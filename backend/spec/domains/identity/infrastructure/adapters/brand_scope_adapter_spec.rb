require "rails_helper"

RSpec.describe Identity::Infrastructure::Adapters::BrandScopeAdapter do
  shared_examples "an Identity canonical immutable UUID reference" do |reference_class|
    it "constructs an immutable value with coherent equality and hashing" do
      canonical_value = "aaaaaaaa-aaaa-0000-0000-aaaaaaaaaaaa"
      mutable_source = canonical_value.dup

      reference = reference_class.new(mutable_source)
      equivalent = reference_class.new(canonical_value)
      mutable_source.replace("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb")

      expect(reference.value).to eq(canonical_value)
      expect(reference.value).not_to equal(mutable_source)
      expect(reference.value).to be_frozen
      expect(reference).to be_frozen
      expect(reference).to eq(equivalent)
      expect(reference).to eql(equivalent)
      expect(reference.hash).to eq(equivalent.hash)
    end

    it "rejects noncanonical values without imposing UUID version semantics" do
      canonical_value = "aaaaaaaa-aaaa-0000-0000-aaaaaaaaaaaa"
      invalid_values = [ nil, 123, "", canonical_value.upcase, "aaaaaaaa-aaaa-0000-0000-aaaaaaaaaaa" ]

      expect { reference_class.new(canonical_value) }.not_to raise_error
      invalid_values.each do |value|
        expect do
          reference_class.new(value)
        end.to raise_error(ArgumentError, "value must be a canonical UUID")
      end
    end
  end

  describe "Identity reference values" do
    {
      "IdentityBrandReference" => Identity::Application::Contracts::IdentityBrandReference,
      "SafeFailureReference" => Identity::Application::Contracts::SafeFailureReference
    }.each do |name, reference_class|
      describe name do
        include_examples "an Identity canonical immutable UUID reference", reference_class
      end
    end
  end

  let(:identity_brand_reference) do
    Identity::Application::Contracts::IdentityBrandReference.new(
      "11111111-1111-1111-1111-111111111111"
    )
  end
  let(:brand_brand_reference) do
    BrandManagement::Application::Contracts::BrandReference.new(identity_brand_reference.value)
  end
  it "maps a complete Brand result into immutable Identity-owned evidence" do
    ancestry = BrandManagement::Application::Contracts::BrandAncestry.new(
      brand_id: brand_brand_reference
    )
    brand_result = BrandManagement::Application::Contracts::ResolveBrandAncestryResult.resolved(ancestry)

    result = described_adapter(brand_result).call(identity_brand_reference)

    expect(result).to be_resolved
    expect(result.evidence.brand_id.value).to eq(identity_brand_reference.value)
    expect(result.evidence).to be_frozen
    expect(result.evidence.brand_id).to be_a(Identity::Application::Contracts::IdentityBrandReference)
  end

  it "maps all non-success normal Brand outcomes" do
    result_class = BrandManagement::Application::Contracts::ResolveBrandAncestryResult

    expect(described_adapter(result_class.not_found).call(identity_brand_reference)).to be_not_found
    expect(described_adapter(result_class.invalid).call(identity_brand_reference)).to be_invalid
    expect(described_adapter(result_class.inconsistent).call(identity_brand_reference)).to be_inconsistent
  end

  it "returns invalid without calling Brand for a wrong internal input type" do
    brand_query = instance_spy(BrandManagement::Application::Queries::ResolveBrandAncestry)

    result = described_class.new(brand_query: brand_query).call(identity_brand_reference.value)

    expect(result).to be_invalid
    expect(brand_query).not_to have_received(:call)
  end

  it "preserves the exact originating availability reference value" do
    brand_failure_reference = BrandManagement::Application::Contracts::SafeFailureReference.new(
      "33333333-3333-3333-3333-333333333333"
    )
    brand_result = BrandManagement::Application::Contracts::ResolveBrandAncestryResult.unavailable(
      brand_failure_reference
    )

    result = described_adapter(brand_result).call(identity_brand_reference)

    expect(result).to be_unavailable
    expect(result.failure_reference.value).to eq(brand_failure_reference.value)
    expect(result.failure_reference).to be_a(Identity::Application::Contracts::SafeFailureReference)
  end

  it "maps a completed Brand result outside its contract to inconsistent" do
    result = described_adapter(Object.new).call(identity_brand_reference)

    expect(result).to be_inconsistent
    expect(result.evidence).to be_nil
  end

  it "rejects completed ancestry for a different Brand without partial evidence" do
    wrong_brand = BrandManagement::Application::Contracts::BrandReference.new(
      "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
    )
    ancestry = BrandManagement::Application::Contracts::BrandAncestry.new(
      brand_id: wrong_brand
    )
    brand_result = BrandManagement::Application::Contracts::ResolveBrandAncestryResult.resolved(ancestry)

    result = described_adapter(brand_result).call(identity_brand_reference)

    expect(result).to be_inconsistent
    expect(result.evidence).to be_nil
  end

  it "contains the Brand sanitized signal behind an Identity-owned sanitized signal" do
    brand_error = BrandManagement::Application::Errors::UnexpectedFailure.new

    expect do
      brand_query = instance_double(BrandManagement::Application::Queries::ResolveBrandAncestry)
      allow(brand_query).to receive(:call).and_raise(brand_error)
      described_class.new(
        brand_query: brand_query
      ).call(identity_brand_reference)
    end.to raise_error(Identity::Application::Errors::UnexpectedFailure) { |error|
      expect(error.message).to eq("Identity brand scope resolution terminated unexpectedly")
      expect(error.cause).to be_nil
      expect(error.backtrace).to eq([])
      expect(error.backtrace_locations).to be_nil
      expect(error.inspect).not_to include(brand_error.class.name)
    }
  end

  it "sanitizes an unexpected Identity mapping defect instead of returning a normal result" do
    source_message = "protected identity data password=do-not-leak"
    exploding_result_class = Class.new(
      BrandManagement::Application::Contracts::ResolveBrandAncestryResult
    ) do
      define_method(:resolved?) { raise NoMethodError, source_message }
    end
    exploding_result = exploding_result_class.send(:new, status: :resolved)

    expect do
      described_adapter(exploding_result).call(identity_brand_reference)
    end.to raise_error(Identity::Application::Errors::UnexpectedFailure) { |error|
      expect(error.message).to eq("Identity brand scope resolution terminated unexpectedly")
      expect(error.cause).to be_nil
      expect(error.backtrace).to eq([])
      expect(error.backtrace_locations).to be_nil
      expect(error.full_message).not_to include(source_message)
    }
  end

  def described_adapter(brand_result)
    brand_query = instance_double(
      BrandManagement::Application::Queries::ResolveBrandAncestry,
      call: brand_result
    )
    described_class.new(brand_query: brand_query)
  end
end

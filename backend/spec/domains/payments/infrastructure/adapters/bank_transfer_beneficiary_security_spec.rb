require "rails_helper"

RSpec.describe Payments::Infrastructure::Adapters::BankTransferBeneficiarySecurity do
  let(:key) { Base64.strict_encode64("k" * 32) }
  let(:security) { described_class.new(encoded_key: key) }

  it "encrypts account and QR values with authenticated encryption" do
    account_ciphertext = security.encrypt("000011112222", purpose: "account:test")
    qr_ciphertext = security.encrypt(valid_qr_payload, purpose: "qr:test")

    expect(account_ciphertext).not_to include("000011112222")
    expect(qr_ciphertext).not_to include(valid_qr_payload)
    expect(security.decrypt(account_ciphertext, purpose: "account:test")).to eq("000011112222")
    expect(security.decrypt(qr_ciphertext, purpose: "qr:test")).to eq(valid_qr_payload)
  end

  it "rejects a wrong key, purpose, malformed key, and tampered ciphertext" do
    ciphertext = security.encrypt("000011112222", purpose: "account:test")

    expect { security.decrypt(ciphertext, purpose: "account:other") }
      .to raise_error(described_class::InvalidConfiguration)
    expect do
      described_class.new(encoded_key: Base64.strict_encode64("short"))
        .encrypt("value", purpose: "account:test")
    end
      .to raise_error(described_class::InvalidConfiguration)
    expect { security.decrypt("#{ciphertext}x", purpose: "account:test") }
      .to raise_error(described_class::InvalidConfiguration)
  end

  it "accepts only structurally valid EMVCo QR payloads with a correct CRC" do
    expect(security.validate_qr_payload!(valid_qr_payload)).to eq(valid_qr_payload)
    expect { security.validate_qr_payload!(valid_qr_payload.sub(/\z/, "0")) }
      .to raise_error(described_class::InvalidConfiguration)
    expect { security.validate_qr_payload!("0002016304FFFF") }
      .to raise_error(described_class::InvalidConfiguration)
  end

  def valid_qr_payload
    prefix = "0002010102115802VN6304"
    "#{prefix}#{format('%04X', security.crc16(prefix))}"
  end
end

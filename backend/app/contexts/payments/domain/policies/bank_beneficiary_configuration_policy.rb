require "json"

module Payments
  module Domain
    module Policies
      class BankBeneficiaryConfigurationPolicy
        MAXIMUM_QR_BYTES = 512

        Plan = Data.define(
          :configuration_id, :brand_id, :organization_id, :branch_id, :version,
          :supersedes_configuration_id, :bank_name, :account_holder,
          :account_number, :qr_payload
        ) do
          def canonical_payload
            JSON.generate(
              "account_holder" => account_holder,
              "account_number" => account_number,
              "bank_name" => bank_name,
              "branch_id" => branch_id,
              "qr_payload" => qr_payload,
              "version" => version
            )
          end
        end

        def plan(configuration_id:, brand_id:, organization_id:, branch_id:, current_version:,
          current_configuration_id:, bank_name:, account_holder:, account_number:,
          qr_payload: nil)
          Plan.new(
            configuration_id:,
            brand_id:,
            organization_id:,
            branch_id:,
            version: current_version ? Integer(current_version) + 1 : 1,
            supersedes_configuration_id: current_configuration_id,
            bank_name: validated_text(bank_name, 160, "bank name"),
            account_holder: validated_text(account_holder, 160, "account holder"),
            account_number: validated_account_number(account_number),
            qr_payload: qr_payload.to_s.empty? ? nil : validate_qr_payload!(qr_payload)
          )
        rescue ArgumentError, TypeError
          raise Errors::RuleViolation.new(
            "bank_beneficiary_configuration_invalid",
            "Bank beneficiary configuration is invalid"
          )
        end

        def validate_qr_payload!(value)
          payload = validated_text(value, MAXIMUM_QR_BYTES, "QR payload", bytes: true)
          unless payload.ascii_only? && payload.match?(/\A[ -~]+\z/)
            invalid_qr!("QR payload must be printable ASCII")
          end

          fields = parse_tlv(payload)
          invalid_qr!("QR payload format is unsupported") unless fields.first == [ "00", "01" ]
          unless fields.last&.first == "63" && fields.last&.last&.match?(/\A[0-9A-Fa-f]{4}\z/)
            invalid_qr!("QR checksum field is missing")
          end
          expected = format("%04X", crc16(payload.byteslice(0, payload.bytesize - 4)))
          unless expected == fields.last.last.upcase
            invalid_qr!("QR checksum is invalid")
          end

          payload.freeze
        rescue EncodingError
          invalid_qr!("QR payload encoding is invalid")
        end

        def crc16(value)
          value.to_s.bytes.reduce(0xFFFF) do |crc, byte|
            current = crc ^ (byte << 8)
            8.times do
              current = (current & 0x8000).zero? ? (current << 1) : ((current << 1) ^ 0x1021)
              current &= 0xFFFF
            end
            current
          end
        end

        private

        def validated_text(value, maximum, label, bytes: false)
          size = bytes && value.respond_to?(:bytesize) ? value.bytesize : value&.length
          unless value.is_a?(String) && size&.between?(1, maximum) && value == value.strip &&
              !value.match?(/[[:cntrl:]]/)
            raise Errors::RuleViolation.new(
              "bank_beneficiary_configuration_invalid", "#{label} is invalid"
            )
          end

          value.freeze
        end

        def validated_account_number(value)
          account = validated_text(value, 64, "account identifier")
          unless account.match?(/\A[A-Za-z0-9][A-Za-z0-9 -]*[A-Za-z0-9]\z|\A[A-Za-z0-9]\z/) &&
              account.delete(" -").length.between?(4, 34)
            raise Errors::RuleViolation.new(
              "bank_beneficiary_configuration_invalid", "account identifier is invalid"
            )
          end

          account
        end

        def parse_tlv(payload)
          fields = []
          offset = 0
          while offset < payload.bytesize
            invalid_qr!("QR payload is truncated") if payload.bytesize - offset < 4
            tag = payload.byteslice(offset, 2)
            length_text = payload.byteslice(offset + 2, 2)
            unless tag.match?(/\A\d{2}\z/) && length_text.match?(/\A\d{2}\z/)
              invalid_qr!("QR tag is invalid")
            end
            length = Integer(length_text, 10)
            field_value = payload.byteslice(offset + 4, length)
            invalid_qr!("QR field is truncated") unless field_value&.bytesize == length

            fields << [ tag, field_value ]
            offset += 4 + length
          end
          fields
        end

        def invalid_qr!(message)
          raise Errors::RuleViolation.new("bank_beneficiary_qr_invalid", message)
        end
      end
    end
  end
end

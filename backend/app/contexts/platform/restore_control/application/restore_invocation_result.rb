require "digest"

module Platform
  module RestoreControl
    module Application
      class RestoreInvocationResult
        Evidence = Data.define(:content, :content_digest, :validation_outcome, :tool_metadata)

        attr_reader :process_identity, :exit_status, :evidence

        def self.success(process_identity:, exit_status:, evidence:)
          new(process_identity:, exit_status:, evidence:)
        end

        def self.capture(process_identity:, exit_status:, evidence:)
          new(process_identity:, exit_status:, evidence:)
        end

        def initialize(process_identity:, exit_status:, evidence:)
          raise ArgumentError, "invalid process_identity" unless process_identity.is_a?(String) && !process_identity.empty?
          raise ArgumentError, "invalid exit_status" unless exit_status.is_a?(Integer)
          raise ArgumentError, "invalid evidence" unless evidence.instance_of?(Hash)

          @process_identity = process_identity.dup.freeze
          @exit_status = exit_status
          @evidence = evidence.to_h do |type, entry|
            content = entry.fetch(:content).dup.freeze
            digest = entry.fetch(:content_digest, Digest::SHA256.hexdigest(content))
            unless Digest::SHA256.hexdigest(content) == digest
              raise ArgumentError, "evidence content digest mismatch"
            end
            item = Evidence.new(
              content:, content_digest: digest.dup.freeze,
              validation_outcome: entry.fetch(:validation_outcome, "passed").dup.freeze,
              tool_metadata: entry.fetch(:tool_metadata, {}).transform_keys(&:dup).transform_values(&:dup).freeze
            ).freeze
            [ type.to_s.dup.freeze, item ]
          end.freeze
          freeze
        end

        def success?
          exit_status.zero?
        end
      end
    end
  end
end

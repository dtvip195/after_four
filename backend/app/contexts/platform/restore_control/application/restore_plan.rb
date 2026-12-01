require "digest"
require "json"

module Platform
  module RestoreControl
    module Application
      class RestorePlan
        attr_reader :source_artifact, :target_attestation

        def initialize(source_artifact:, target_attestation:)
          unless source_artifact.is_a?(Domain::SourceArtifactDescriptor) &&
              target_attestation.is_a?(Domain::TargetGenerationAttestation)
            raise ArgumentError, "restore plan requires verified source and target descriptors"
          end

          @source_artifact = source_artifact
          @target_attestation = target_attestation
          freeze
        end

        def self.from_h(value)
          attributes = value.transform_keys(&:to_s)
          new(
            source_artifact: Domain::SourceArtifactDescriptor.from_h(attributes.fetch("source_artifact")),
            target_attestation: Domain::TargetGenerationAttestation.from_h(attributes.fetch("target_attestation"))
          )
        end

        def to_h
          {
            "source_artifact" => source_artifact.to_h,
            "target_attestation" => target_attestation.to_h
          }.freeze
        end

        def fingerprint
          Digest::SHA256.hexdigest(JSON.generate(to_h))
        end

        def ==(other)
          other.instance_of?(self.class) && other.to_h == to_h
        end
        alias eql? ==

        def hash
          [ self.class, to_h ].hash
        end
      end
    end
  end
end

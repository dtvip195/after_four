require "digest"
require "json"

module Platform
  module RestoreControl
    module Domain
      class SourceArtifactDescriptor
        VERSION = "after-four.restore-source.v1"
        IDENTIFIER = /\A[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*\z/
        SAFE_IDENTITY = /\A[A-Za-z0-9][A-Za-z0-9._:\/-]*\z/

        attr_reader :version, :kind, :identity, :content_digest, :byte_size

        def initialize(kind:, identity:, content_digest:, byte_size:, version: VERSION)
          raise ArgumentError, "invalid source descriptor version" unless version == VERSION
          validate_identifier(kind, IDENTIFIER, 120, "source artifact kind")
          validate_identifier(identity, SAFE_IDENTITY, 240, "source artifact identity")
          unless content_digest.is_a?(String) && content_digest.match?(/\A[0-9a-f]{64}\z/)
            raise ArgumentError, "invalid source artifact digest"
          end
          unless byte_size.is_a?(Integer) && byte_size >= 0
            raise ArgumentError, "invalid source artifact byte size"
          end

          @version = version.dup.freeze
          @kind = kind.dup.freeze
          @identity = identity.dup.freeze
          @content_digest = content_digest.dup.freeze
          @byte_size = byte_size
          freeze
        end

        def self.from_h(value)
          attributes = value.transform_keys(&:to_s)
          new(
            version: attributes.fetch("version"),
            kind: attributes.fetch("kind"),
            identity: attributes.fetch("identity"),
            content_digest: attributes.fetch("content_digest"),
            byte_size: Integer(attributes.fetch("byte_size"))
          )
        end

        def to_h
          {
            "version" => version,
            "kind" => kind,
            "identity" => identity,
            "content_digest" => content_digest,
            "byte_size" => byte_size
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

        private

        def validate_identifier(value, pattern, maximum, name)
          valid = value.is_a?(String) && value.length <= maximum && value.match?(pattern)
          raise ArgumentError, "invalid #{name}" unless valid
        end
      end
    end
  end
end

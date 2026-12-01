require "digest"

module Platform
  module RestoreControl
    module Infrastructure
      class FileSourceArtifactDescriptor
        def self.call(path:, kind:, identity:)
          Domain::SourceArtifactDescriptor.new(
            kind:,
            identity:,
            content_digest: Digest::SHA256.file(path).hexdigest,
            byte_size: File.size(path)
          )
        end
      end
    end
  end
end

# frozen_string_literal: true

module AfterFour
  module GateC2
    class EvidenceTransfer
      MANIFEST_LINE = /\A([0-9a-f]{64})  ([A-Za-z0-9][A-Za-z0-9._-]{0,127})\z/
      SHA256 = /\A[0-9a-f]{64}\z/

      def transfer_and_verify!(source:, destination:, expected_manifest_sha256:, execution_id:)
        source_path = Pathname.new(source)
        destination_path = Pathname.new(destination)
        reject!("TRANSFER_SOURCE_INVALID") if source_path.symlink? || !source_path.directory?
        reject!("TRANSFER_DESTINATION_EXISTS") if destination_path.exist? || destination_path.symlink?
        reject!("TRANSFER_MANIFEST_SHA256_INVALID") unless expected_manifest_sha256.match?(SHA256)
        manifest_path = source_path.join("MANIFEST.sha256")
        reject!("TRANSFER_MANIFEST_INVALID") if manifest_path.symlink? || !manifest_path.file?
        manifest_bytes = manifest_path.binread
        reject!("TRANSFER_MANIFEST_HASH_MISMATCH") unless Digest::SHA256.hexdigest(manifest_bytes) == expected_manifest_sha256
        entries = parse_manifest(manifest_bytes)
        validate_source_set!(source_path, entries)

        staging = destination_path.sub_ext(".partial-#{Process.pid}")
        reject!("TRANSFER_STAGING_EXISTS") if staging.exist?
        staging.mkpath
        (entries.keys + [ "MANIFEST.sha256" ]).each do |name|
          FileUtils.copy_file(source_path.join(name), staging.join(name))
        end
        verify_destination!(staging, entries, expected_manifest_sha256)
        staging.rename(destination_path)
        {
          "status" => "PASS",
          "execution_id" => execution_id,
          "transferred_at" => Time.now.iso8601,
          "source" => source_path.expand_path.to_s,
          "destination" => destination_path.expand_path.to_s,
          "manifest_sha256" => expected_manifest_sha256,
          "artifacts" => entries
        }
      rescue SystemCallError => error
        reject!("TRANSFER_IO_FAILED", error.message)
      ensure
        FileUtils.remove_entry(staging) if defined?(staging) && staging&.exist?
      end

      private

      def parse_manifest(bytes)
        lines = bytes.lines(chomp: true)
        reject!("TRANSFER_MANIFEST_INVALID") if lines.empty?
        entries = lines.to_h do |line|
          match = line.match(MANIFEST_LINE)
          reject!("TRANSFER_MANIFEST_INVALID") unless match
          [ match[2], match[1] ]
        end
        reject!("TRANSFER_MANIFEST_DUPLICATE") unless entries.length == lines.length
        entries
      end

      def validate_source_set!(source, entries)
        actual = source.children.map do |path|
          reject!("TRANSFER_SOURCE_ENTRY_INVALID") if path.symlink? || !path.file?
          path.basename.to_s
        end.sort
        reject!("TRANSFER_SOURCE_SET_INVALID") unless actual == (entries.keys + [ "MANIFEST.sha256" ]).sort
        entries.each do |name, expected|
          reject!("TRANSFER_SOURCE_HASH_MISMATCH") unless Digest::SHA256.file(source.join(name)).hexdigest == expected
        end
      end

      def verify_destination!(destination, entries, manifest_sha256)
        entries.each do |name, expected|
          reject!("TRANSFER_DESTINATION_HASH_MISMATCH") unless Digest::SHA256.file(destination.join(name)).hexdigest == expected
        end
        reject!("TRANSFER_DESTINATION_MANIFEST_MISMATCH") unless Digest::SHA256.file(destination.join("MANIFEST.sha256")).hexdigest == manifest_sha256
      end

      def reject!(code, message = "Gate C2 evidence transfer rejected")
        raise Failure.new(code, message, 50)
      end
    end
  end
end

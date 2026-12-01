# frozen_string_literal: true

module AfterFour
  module GateC2
    class BuildContextBinding
      DEFAULT_DOCKERFILE = "tools/gate_c2/runner/Dockerfile"
      BUILD_CONTEXT_TOKEN = "<BUILD_CONTEXT>"
      EVIDENCE_ROOT_TOKEN = "<ABSOLUTE_EVIDENCE_ROOT>"
      BASE_CONTEXT_NAME = "gate-c2-historical-base"
      BASE_LAYOUT_DIRECTORY = "historical-base-oci"
      BUILDKIT_FRONTEND_IMAGE = "docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e"
      BUILDKIT_FRONTEND_PLATFORM_MANIFEST = "sha256:c8678869a83fab70232869ba24acc1c0be661f4d65135c0eeacb6a8e78420fdd"
      SBOM_SCANNER_IMAGE = "docker/buildkit-syft-scanner@sha256:873a7458c3c8ac8e32c7b796c10e1600b07b963d2aa000a72a2d97aaaa2d6315"
      SBOM_SCANNER_PLATFORM_MANIFEST = "sha256:eecdb89c2cd84b80868ea748063edb7225576994dbeac439c6b831092eeb4bff"
      SHA256 = /\A[0-9a-f]{64}\z/

      attr_reader :context_root, :dockerfile_path, :identity

      def initialize(context_root:, dockerfile: DEFAULT_DOCKERFILE)
        @context_root = resolve_context(context_root)
        @identity = load_identity
        @dockerfile_path = resolve_dockerfile(dockerfile)
        validate_source_manifest!
        validate_identity!
      end

      def build_command(platform:, tag:, base_image_digest:)
        [
          "docker", "buildx", "build", "--platform", platform,
          "--file", dockerfile_path.to_s, "--tag", tag,
          "--build-context", base_layout_reference(base_layout_root.realpath.to_s, base_image_digest),
          "--load", "--no-cache", "--pull=false", "--network=none", "--provenance=true",
          "--attest", "type=sbom,generator=#{SBOM_SCANNER_IMAGE}",
          context_root.to_s
        ]
      end

      def build_command_template(platform:, tag:, base_image_digest:)
        [
          "docker", "buildx", "build", "--platform", platform,
          "--file", "#{BUILD_CONTEXT_TOKEN}/#{DEFAULT_DOCKERFILE}", "--tag", tag,
          "--build-context",
          base_layout_reference("#{EVIDENCE_ROOT_TOKEN}/#{BASE_LAYOUT_DIRECTORY}", base_image_digest),
          "--load", "--no-cache", "--pull=false", "--network=none", "--provenance=true",
          "--attest", "type=sbom,generator=#{SBOM_SCANNER_IMAGE}",
          BUILD_CONTEXT_TOKEN
        ]
      end

      def validate_request!(request)
        schema_version = request.fetch("schema_version", nil)
        reject!("BUILD_REQUEST_SCHEMA_UNSUPPORTED") unless %w[
          after-four-gate-c2-successor-build-request-v1
          after-four-gate-c2-successor-build-request-v2
        ].include?(schema_version)
        legacy_v1 = schema_version == "after-four-gate-c2-successor-build-request-v1"
        expected = {
          "source_commit" => identity.fetch("source_commit"),
          "source_manifest_sha256" => identity.fetch("source_manifest_sha256"),
          "build_context_sha256" => Digest::SHA256.file(context_root.join("BUILD_CONTEXT_IDENTITY.json")).hexdigest
        }
        reject!("BUILD_REQUEST_IDENTITY_INVALID") unless request.values_at(*expected.keys) == expected.values
        unless legacy_v1
          supply_chain = {
            "buildkit_frontend_image_digest" => BUILDKIT_FRONTEND_IMAGE,
            "buildkit_frontend_platform_manifest_digest" => BUILDKIT_FRONTEND_PLATFORM_MANIFEST,
            "sbom_scanner_image_digest" => SBOM_SCANNER_IMAGE,
            "sbom_scanner_platform_manifest_digest" => SBOM_SCANNER_PLATFORM_MANIFEST,
            "sbom_scanner_version" => "1.12.1",
            "sbom_scanner_syft_version" => "1.51.0",
            "syft_version" => "1.57.2",
            "syft_binary_sha256" => "a55d46242c69903c31c10fdceb4579a9f712280b6994001949f8ef634558a99f",
            "grype_version" => "0.121.3",
            "grype_binary_sha256" => "13904166719c73277fe6b1ebc2636063627b802302787f5831ad4a545a9b93ab"
          }
          reject!("BUILD_SUPPLY_CHAIN_IDENTITY_INVALID") unless request.values_at(*supply_chain.keys) == supply_chain.values
          reject!("BUILD_SUPPLY_CHAIN_IDENTITY_INVALID") unless request.fetch("build_toolchain_identity_sha256", nil)&.match?(SHA256)
          reject!("BUILD_FRONTEND_IDENTITY_INVALID") unless
            dockerfile_path.binread.lines.first&.chomp == "# syntax=#{BUILDKIT_FRONTEND_IMAGE}"
        end
        validate_base_layout!(
          base_image_digest: request.fetch("base_runner_image_digest"),
          platform_manifest_digest: request.fetch("base_runner_platform_manifest_digest"),
          platform: request.fetch("platform")
        )
        command_method = legacy_v1 ? :legacy_build_command_template : :build_command_template
        command = send(
          command_method, platform: request.fetch("platform"), tag: request.fetch("target_image_tag"),
          base_image_digest: request.fetch("base_runner_image_digest")
        )
        reject!("BUILD_REQUEST_COMMAND_INVALID") unless request.fetch("build_command_template") == command

        true
      rescue KeyError
        reject!("BUILD_REQUEST_IDENTITY_INVALID")
      end

      def validate_toolchain_identity!(request, bytes)
        return true if request.fetch("schema_version", nil) == "after-four-gate-c2-successor-build-request-v1"

        reject!("BUILD_TOOLCHAIN_IDENTITY_MISSING") unless bytes.is_a?(String)
        BuildToolchainIdentity.validate!(
          bytes: bytes, expected_sha256: request.fetch("build_toolchain_identity_sha256")
        )
      rescue KeyError
        reject!("BUILD_TOOLCHAIN_IDENTITY_MISSING")
      end

      private

      def legacy_build_command_template(platform:, tag:, base_image_digest:)
        [
          "docker", "buildx", "build", "--platform", platform,
          "--file", "#{BUILD_CONTEXT_TOKEN}/#{DEFAULT_DOCKERFILE}", "--tag", tag,
          "--build-context",
          base_layout_reference("#{EVIDENCE_ROOT_TOKEN}/#{BASE_LAYOUT_DIRECTORY}", base_image_digest),
          "--load", "--no-cache", "--pull=false", "--network=none", "--provenance=true", "--sbom=true",
          BUILD_CONTEXT_TOKEN
        ]
      end

      def base_layout_root
        context_root.dirname.join(BASE_LAYOUT_DIRECTORY)
      end

      def base_layout_reference(root, base_image_digest)
        digest = base_image_digest.to_s[/@sha256:([0-9a-f]{64})\z/, 1]
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless digest
        "#{BASE_CONTEXT_NAME}=oci-layout://#{root}@sha256:#{digest}"
      end

      def validate_base_layout!(base_image_digest:, platform_manifest_digest:, platform:)
        root = base_layout_root
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless root.directory? && !root.symlink?
        marker = JSON.parse(root.join("oci-layout").binread, allow_duplicate_key: false)
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless marker == { "imageLayoutVersion" => "1.0.0" }
        index_digest = base_image_digest.to_s[/@sha256:([0-9a-f]{64})\z/, 1]
        platform_digest = platform_manifest_digest.to_s[/\Asha256:([0-9a-f]{64})\z/, 1]
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless index_digest && platform_digest
        root_index = JSON.parse(root.join("index.json").binread, allow_duplicate_key: false)
        index_descriptor = root_index.fetch("manifests").find do |descriptor|
          descriptor.fetch("digest", nil) == "sha256:#{index_digest}"
        end
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless
          root_index.fetch("schemaVersion") == 2 &&
            root_index.fetch("mediaType") == "application/vnd.oci.image.index.v1+json" &&
            index_descriptor&.fetch("mediaType", nil) == "application/vnd.oci.image.index.v1+json"
        index_bytes = validated_blob!(root, index_descriptor)
        index = JSON.parse(index_bytes, allow_duplicate_key: false)
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless
          index.fetch("schemaVersion") == 2 &&
            index.fetch("mediaType") == "application/vnd.oci.image.index.v1+json"
        operating_system, architecture = platform.split("/", 2)
        platform_descriptor = index.fetch("manifests").find do |descriptor|
          descriptor.fetch("digest", nil) == "sha256:#{platform_digest}" &&
            descriptor.fetch("platform", {}) == { "architecture" => architecture, "os" => operating_system }
        end
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless platform_descriptor
        platform_bytes = validated_blob!(root, platform_descriptor)
        manifest = JSON.parse(platform_bytes, allow_duplicate_key: false)
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless
          manifest.fetch("schemaVersion") == 2 &&
            manifest.fetch("mediaType") == "application/vnd.oci.image.manifest.v1+json"
        ([manifest.fetch("config")] + manifest.fetch("layers")).each do |descriptor|
          validated_blob!(root, descriptor)
        end
      rescue Errno::ENOENT, Errno::EACCES, JSON::ParserError, KeyError, TypeError
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID")
      end

      def validated_blob!(root, descriptor)
        digest = descriptor.fetch("digest").to_s[/\Asha256:([0-9a-f]{64})\z/, 1]
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless digest
        path = root.join("blobs/sha256", digest)
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless path.file? && !path.symlink?
        bytes = path.binread
        reject!("BASE_RUNNER_OCI_LAYOUT_INVALID") unless
          Digest::SHA256.hexdigest(bytes) == digest && descriptor.fetch("size") == bytes.bytesize
        bytes
      end

      def resolve_context(value)
        path = Pathname(value).expand_path
        reject!("BUILD_CONTEXT_PATH_INVALID") unless path.directory? && !path.symlink?
        path.realpath
      rescue Errno::ENOENT, Errno::EACCES
        reject!("BUILD_CONTEXT_PATH_INVALID")
      end

      def resolve_dockerfile(value)
        relative = Pathname(value)
        reject!("BUILD_DOCKERFILE_PATH_INVALID") if relative.absolute? || relative.each_filename.any? { |part| part == ".." }
        candidate = context_root.join(relative).cleanpath
        reject!("BUILD_DOCKERFILE_PATH_INVALID") unless candidate.file? && !candidate.symlink?
        resolved = candidate.realpath
        reject!("BUILD_DOCKERFILE_PATH_INVALID") unless inside_context?(resolved)
        resolved
      rescue Errno::ENOENT, Errno::EACCES
        reject!("BUILD_DOCKERFILE_PATH_INVALID")
      end

      def inside_context?(path)
        path.to_s.start_with?("#{context_root}/")
      end

      def load_identity
        path = context_root.join("BUILD_CONTEXT_IDENTITY.json")
        reject!("BUILD_CONTEXT_IDENTITY_INVALID") unless path.file? && !path.symlink?
        JSON.parse(path.binread)
      rescue JSON::ParserError
        reject!("BUILD_CONTEXT_IDENTITY_INVALID")
      end

      def validate_identity!
        expected_relative = dockerfile_path.relative_path_from(context_root).to_s
        reject!("BUILD_DOCKERFILE_IDENTITY_INVALID") unless identity.fetch("dockerfile") == expected_relative
        reject!("BUILD_DOCKERFILE_IDENTITY_INVALID") unless identity.fetch("dockerfile_sha256") == Digest::SHA256.file(dockerfile_path).hexdigest
      rescue KeyError
        reject!("BUILD_CONTEXT_IDENTITY_INVALID")
      end

      def validate_source_manifest!
        manifest_path = context_root.join("SOURCE_SHA256SUMS")
        reject!("BUILD_SOURCE_MANIFEST_INVALID") unless manifest_path.file? && !manifest_path.symlink?
        bytes = manifest_path.binread
        reject!("BUILD_SOURCE_MANIFEST_INVALID") unless Digest::SHA256.hexdigest(bytes) == identity.fetch("source_manifest_sha256")
        entries = bytes.lines(chomp: true).map { |line| parse_manifest_line(line) }
        reject!("BUILD_SOURCE_MANIFEST_INVALID") unless entries.length == entries.map(&:first).uniq.length
        entries.each { |path, mode, sha256| validate_manifest_entry!(path, mode, sha256) }
        actual = context_root.glob("**/*", File::FNM_DOTMATCH).select(&:file?).map do |path|
          path.relative_path_from(context_root).to_s
        end
        expected = entries.map(&:first) + %w[BUILD_CONTEXT_IDENTITY.json SOURCE_SHA256SUMS]
        reject!("BUILD_SOURCE_MANIFEST_INVALID") unless actual.sort == expected.sort
      rescue KeyError
        reject!("BUILD_CONTEXT_IDENTITY_INVALID")
      end

      def parse_manifest_line(line)
        match = line.match(/\A([0-9a-f]{64})  ([0-7]{4})  (.+)\z/)
        reject!("BUILD_SOURCE_MANIFEST_INVALID") unless match
        path = Pathname(match[3])
        reject!("BUILD_SOURCE_MANIFEST_INVALID") if path.absolute? || path.each_filename.any? { |part| part == ".." }
        [path.to_s, match[2], match[1]]
      end

      def validate_manifest_entry!(relative, mode, sha256)
        path = context_root.join(relative)
        reject!("BUILD_SOURCE_MANIFEST_INVALID") unless path.file? && !path.symlink? && inside_context?(path.realpath)
        reject!("BUILD_SOURCE_MANIFEST_INVALID") unless format("%04o", path.stat.mode & 0o777) == mode
        reject!("BUILD_SOURCE_MANIFEST_INVALID") unless Digest::SHA256.file(path).hexdigest == sha256
      end

      def reject!(code)
        raise Failure.new(code, "Gate C2 build context binding rejected", 10)
      end
    end
  end
end

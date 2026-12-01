# frozen_string_literal: true

require_relative "test_helper"

class BuildContextBindingTest < Minitest::Test
  FRONTEND_IMAGE = "docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e"
  SBOM_SCANNER_IMAGE = "docker/buildkit-syft-scanner@sha256:873a7458c3c8ac8e32c7b796c10e1600b07b963d2aa000a72a2d97aaaa2d6315"
  SBOM_SCANNER_PLATFORM_MANIFEST = "sha256:eecdb89c2cd84b80868ea748063edb7225576994dbeac439c6b831092eeb4bff"

  def supply_chain_request_fields
    {
      "buildkit_frontend_image_digest" => FRONTEND_IMAGE,
      "buildkit_frontend_platform_manifest_digest" => AfterFour::GateC2::BuildContextBinding::BUILDKIT_FRONTEND_PLATFORM_MANIFEST,
      "sbom_scanner_image_digest" => SBOM_SCANNER_IMAGE,
      "sbom_scanner_platform_manifest_digest" => SBOM_SCANNER_PLATFORM_MANIFEST,
      "sbom_scanner_version" => "1.12.1", "sbom_scanner_syft_version" => "1.51.0",
      "build_toolchain_identity_sha256" => "9" * 64,
      "syft_version" => "1.57.2",
      "syft_binary_sha256" => "a55d46242c69903c31c10fdceb4579a9f712280b6994001949f8ef634558a99f",
      "grype_version" => "0.121.3",
      "grype_binary_sha256" => "13904166719c73277fe6b1ebc2636063627b802302787f5831ad4a545a9b93ab"
    }
  end

  def materialize(dockerfile_contents: "# syntax=#{FRONTEND_IMAGE}\nFROM scratch\n")
    root = Pathname(Dir.mktmpdir("gate-c2-build-context-"))
    directory = root.join("build-context")
    directory.mkpath
    dockerfile = directory.join("tools/gate_c2/runner/Dockerfile")
    dockerfile.dirname.mkpath
    dockerfile.binwrite(dockerfile_contents)
    source_path = directory.join("source.txt")
    source_path.binwrite("synthetic\n")
    source_manifest = [dockerfile, source_path].map do |path|
      relative = path.relative_path_from(directory)
      "#{Digest::SHA256.file(path).hexdigest}  #{format('%04o', path.stat.mode & 0o777)}  #{relative}\n"
    end.sort.join
    directory.join("SOURCE_SHA256SUMS").binwrite(source_manifest)
    identity = {
      "source_commit" => "1" * 40,
      "source_manifest_sha256" => Digest::SHA256.hexdigest(source_manifest),
      "dockerfile" => "tools/gate_c2/runner/Dockerfile",
      "dockerfile_sha256" => Digest::SHA256.file(dockerfile).hexdigest
    }
    directory.join("BUILD_CONTEXT_IDENTITY.json").binwrite(JSON.generate(identity) + "\n")
    create_base_layout(root.join("historical-base-oci"))
    directory
  end

  def create_base_layout(root)
    blobs = root.join("blobs/sha256")
    blobs.mkpath
    config_bytes = JSON.generate("architecture" => "arm64", "os" => "linux")
    config_sha256 = Digest::SHA256.hexdigest(config_bytes)
    blobs.join(config_sha256).binwrite(config_bytes)
    platform_bytes = JSON.generate(
      "schemaVersion" => 2,
      "mediaType" => "application/vnd.oci.image.manifest.v1+json",
      "config" => {
        "mediaType" => "application/vnd.oci.image.config.v1+json",
        "digest" => "sha256:#{config_sha256}",
        "size" => config_bytes.bytesize
      },
      "layers" => []
    )
    platform_sha256 = Digest::SHA256.hexdigest(platform_bytes)
    blobs.join(platform_sha256).binwrite(platform_bytes)
    index_bytes = JSON.generate(
      "schemaVersion" => 2,
      "mediaType" => "application/vnd.oci.image.index.v1+json",
      "manifests" => [{
        "mediaType" => "application/vnd.oci.image.manifest.v1+json",
        "digest" => "sha256:#{platform_sha256}",
        "size" => platform_bytes.bytesize,
        "platform" => { "architecture" => "arm64", "os" => "linux" }
      }]
    )
    index_sha256 = Digest::SHA256.hexdigest(index_bytes)
    blobs.join(index_sha256).binwrite(index_bytes)
    root.join("index.json").binwrite(JSON.generate(
      "schemaVersion" => 2,
      "mediaType" => "application/vnd.oci.image.index.v1+json",
      "manifests" => [{
        "mediaType" => "application/vnd.oci.image.index.v1+json",
        "digest" => "sha256:#{index_sha256}",
        "size" => index_bytes.bytesize
      }]
    ))
    root.join("oci-layout").binwrite(JSON.generate("imageLayoutVersion" => "1.0.0"))
  end

  def base_identities(context)
    root = context.dirname.join("historical-base-oci")
    layout_index = JSON.parse(root.join("index.json").binread)
    index_sha256 = layout_index.fetch("manifests").fetch(0).fetch("digest").delete_prefix("sha256:")
    index = JSON.parse(root.join("blobs/sha256", index_sha256).binread)
    platform_sha256 = index.fetch("manifests").fetch(0).fetch("digest").delete_prefix("sha256:")
    ["synthetic-base@sha256:#{index_sha256}", "sha256:#{platform_sha256}"]
  end

  def test_command_is_absolute_and_independent_of_current_working_directory
    context = materialize
    binding = AfterFour::GateC2::BuildContextBinding.new(context_root: context)

    commands = [Dir.pwd, Dir.tmpdir].map do |working_directory|
      Dir.chdir(working_directory) do
        binding.build_command(
          platform: "linux/arm64", tag: "synthetic:one", base_image_digest: base_identities(context).fetch(0)
        )
      end
    end

    assert_equal commands.first, commands.last
    assert_equal context.realpath.to_s, commands.first.last
    file_index = commands.first.index("--file")
    assert_equal context.join("tools/gate_c2/runner/Dockerfile").realpath.to_s, commands.first.fetch(file_index + 1)
    build_context_index = commands.first.index("--build-context")
    assert_equal(
      "gate-c2-historical-base=oci-layout://#{context.dirname.join('historical-base-oci').realpath}" \
        "@#{base_identities(context).fetch(0).split('@').last}",
      commands.first.fetch(build_context_index + 1)
    )
    assert_includes commands.first, "--network=none"
    assert_operator commands.first.index("--network=none"), :<, commands.first.index(context.realpath.to_s)
    assert_includes commands.first, "--attest"
    assert_includes commands.first, "type=sbom,generator=#{SBOM_SCANNER_IMAGE}"
    refute_includes commands.first, "--sbom=true"
  ensure
    FileUtils.remove_entry(context.dirname) if context&.exist?
  end

  def test_rejects_mutable_frontend_reference
    context = materialize(dockerfile_contents: "# syntax=docker/dockerfile:1.7\nFROM scratch\n")
    binding = AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    request = {
      "schema_version" => "after-four-gate-c2-successor-build-request-v2",
      "source_commit" => binding.identity.fetch("source_commit"),
      "source_manifest_sha256" => binding.identity.fetch("source_manifest_sha256"),
      "build_context_sha256" => Digest::SHA256.file(context.join("BUILD_CONTEXT_IDENTITY.json")).hexdigest,
      "platform" => "linux/arm64", "target_image_tag" => "synthetic:one",
      "base_runner_image_digest" => base_identities(context).fetch(0),
      "base_runner_platform_manifest_digest" => base_identities(context).fetch(1)
    }.merge(supply_chain_request_fields)
    request["build_command_template"] = binding.build_command_template(
      platform: request.fetch("platform"), tag: request.fetch("target_image_tag"),
      base_image_digest: request.fetch("base_runner_image_digest")
    )

    assert_gate_failure("BUILD_FRONTEND_IDENTITY_INVALID") do
      binding.validate_request!(request)
    end
  ensure
    FileUtils.remove_entry(context.dirname) if context&.exist?
  end

  def test_rejects_external_substituted_and_traversal_dockerfiles
    context = materialize
    external = Pathname(Dir.mktmpdir("gate-c2-external-"))
    external_file = external.join("Dockerfile")
    external_file.binwrite("FROM scratch\n")

    [external_file.to_s, "../../Dockerfile"].each do |path|
      assert_gate_failure("BUILD_DOCKERFILE_PATH_INVALID") do
        AfterFour::GateC2::BuildContextBinding.new(context_root: context, dockerfile: path)
      end
    end
  ensure
    FileUtils.remove_entry(context.dirname) if context&.exist?
    FileUtils.remove_entry(external) if external&.exist?
  end

  def test_rejects_symlink_escape_and_identity_mismatch
    context = materialize
    external = Pathname(Dir.mktmpdir("gate-c2-external-"))
    external_file = external.join("Dockerfile")
    external_file.binwrite("FROM scratch\n")
    link = context.join("linked-Dockerfile")
    link.make_symlink(external_file)

    assert_gate_failure("BUILD_DOCKERFILE_PATH_INVALID") do
      AfterFour::GateC2::BuildContextBinding.new(context_root: context, dockerfile: "linked-Dockerfile")
    end

    context.join("tools/gate_c2/runner/Dockerfile").binwrite("FROM busybox\n")
    assert_gate_failure("BUILD_SOURCE_MANIFEST_INVALID") do
      AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    end
  ensure
    FileUtils.remove_entry(context.dirname) if context&.exist?
    FileUtils.remove_entry(external) if external&.exist?
  end

  def test_validates_request_identity_and_exact_canonical_command
    context = materialize
    binding = AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    request = {
      "schema_version" => "after-four-gate-c2-successor-build-request-v2",
      "source_commit" => "1" * 40,
      "source_manifest_sha256" => binding.identity.fetch("source_manifest_sha256"),
      "build_context_sha256" => Digest::SHA256.file(context.join("BUILD_CONTEXT_IDENTITY.json")).hexdigest,
      "platform" => "linux/arm64",
      "target_image_tag" => "synthetic:one",
      "base_runner_image_digest" => base_identities(context).fetch(0),
      "base_runner_platform_manifest_digest" => base_identities(context).fetch(1)
    }.merge(supply_chain_request_fields)
    request["build_command_template"] = binding.build_command_template(
      platform: request.fetch("platform"), tag: request.fetch("target_image_tag"),
      base_image_digest: request.fetch("base_runner_image_digest")
    )

    assert binding.validate_request!(request)
    assert_gate_failure("BUILD_TOOLCHAIN_IDENTITY_MISSING") do
      binding.validate_toolchain_identity!(request, nil)
    end
    refute request.fetch("build_command_template").join(" ").include?(context.to_s)
    assert_includes request.fetch("build_command_template").join(" "),
                    "oci-layout://<ABSOLUTE_EVIDENCE_ROOT>/historical-base-oci@sha256:"
    request.fetch("build_command_template")[request.fetch("build_command_template").index("--file") + 1] = "/tmp/Dockerfile"
    assert_gate_failure("BUILD_REQUEST_COMMAND_INVALID") { binding.validate_request!(request) }

    request = request.merge(
      "build_command_template" => binding.build_command_template(
        platform: "linux/arm64", tag: "synthetic:one", base_image_digest: base_identities(context).fetch(0)
      ),
      "sbom_scanner_image_digest" => "docker/buildkit-syft-scanner:stable-1"
    )
    assert_gate_failure("BUILD_SUPPLY_CHAIN_IDENTITY_INVALID") { binding.validate_request!(request) }

    unsupported = request.merge(
      "schema_version" => "after-four-gate-c2-successor-build-request-v3",
      "sbom_scanner_image_digest" => SBOM_SCANNER_IMAGE
    )
    assert_gate_failure("BUILD_REQUEST_SCHEMA_UNSUPPORTED") { binding.validate_request!(unsupported) }
  ensure
    FileUtils.remove_entry(context.dirname) if context&.exist?
  end


  def test_rejects_modified_or_unlisted_context_inputs
    context = materialize
    context.join("source.txt").binwrite("modified\n")
    assert_gate_failure("BUILD_SOURCE_MANIFEST_INVALID") do
      AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    end

    FileUtils.remove_entry(context.dirname)
    context = materialize
    context.join("unlisted.txt").binwrite("escape\n")
    assert_gate_failure("BUILD_SOURCE_MANIFEST_INVALID") do
      AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    end
  ensure
    FileUtils.remove_entry(context.dirname) if context&.exist?
  end

  def test_build_authorization_entrypoint_rejects_core_decision_without_delegated_provenance
    context = materialize
    binding = AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    request = {
      "schema_version" => "after-four-gate-c2-successor-build-request-v2",
      "request_id" => "SYNTHETIC-TEST-BUILD-1",
      "source_commit" => binding.identity.fetch("source_commit"),
      "source_manifest_sha256" => binding.identity.fetch("source_manifest_sha256"),
      "build_context_sha256" => Digest::SHA256.file(context.join("BUILD_CONTEXT_IDENTITY.json")).hexdigest,
      "platform" => "linux/arm64",
      "target_image_tag" => "synthetic:one",
      "base_runner_image_digest" => base_identities(context).fetch(0),
      "base_runner_platform_manifest_digest" => base_identities(context).fetch(1)
    }.merge(supply_chain_request_fields)
    request["build_command_template"] = binding.build_command_template(
      platform: request.fetch("platform"), tag: request.fetch("target_image_tag"),
      base_image_digest: request.fetch("base_runner_image_digest")
    )
    inputs = Pathname(Dir.mktmpdir("gate-c2-build-decision-"))
    request_path = inputs.join("request.json")
    request_path.binwrite(canonical_json(request))
    request_sha = Digest::SHA256.file(request_path).hexdigest
    decision = {
      "status" => "GATE_C2_SUCCESSOR_BUILD_AUTHORIZED",
      "request_id" => request.fetch("request_id"),
      "build_request_sha256" => request_sha,
      "source_commit" => request.fetch("source_commit"),
      "source_manifest_sha256" => request.fetch("source_manifest_sha256"),
      "build_context_sha256" => request.fetch("build_context_sha256")
    }
    decision_path = inputs.join("decision.json")
    decision_path.binwrite(canonical_json(decision))
    decision_sha = Digest::SHA256.file(decision_path).hexdigest
    command = [
      RbConfig.ruby, File.expand_path("../bin/validate-successor-build-decision", __dir__),
      request_path.to_s, request_sha, context.to_s, decision_path.to_s, decision_sha
    ]

    _stdout, stderr, status = Open3.capture3(*command)
    refute status.success?
    assert_equal 64, status.exitstatus
    assert_includes stderr, "DELEGATED_AUTHORITY_DIRECTORY"
  ensure
    FileUtils.remove_entry(context.dirname) if context&.exist?
    FileUtils.remove_entry(inputs) if inputs&.exist?
  end


  def test_rejects_missing_or_mutated_base_oci_layout
    context = materialize
    binding = AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    base_image_digest, platform_manifest_digest = base_identities(context)
    request = {
      "schema_version" => "after-four-gate-c2-successor-build-request-v2",
      "source_commit" => "1" * 40,
      "source_manifest_sha256" => binding.identity.fetch("source_manifest_sha256"),
      "build_context_sha256" => Digest::SHA256.file(context.join("BUILD_CONTEXT_IDENTITY.json")).hexdigest,
      "platform" => "linux/arm64",
      "target_image_tag" => "synthetic:one",
      "base_runner_image_digest" => base_image_digest,
      "base_runner_platform_manifest_digest" => platform_manifest_digest
    }.merge(supply_chain_request_fields)
    request["build_command_template"] = binding.build_command_template(
      platform: request.fetch("platform"), tag: request.fetch("target_image_tag"),
      base_image_digest: request.fetch("base_runner_image_digest")
    )

    context.dirname.join("historical-base-oci", "oci-layout").binwrite("mutated")
    assert_gate_failure("BASE_RUNNER_OCI_LAYOUT_INVALID") { binding.validate_request!(request) }
  ensure
    FileUtils.remove_entry(context.dirname) if context&.exist?
  end
end

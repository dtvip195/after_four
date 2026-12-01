# frozen_string_literal: true

require_relative "test_helper"

class BuildContextBindingTest < Minitest::Test
  def materialize
    directory = Pathname(Dir.mktmpdir("gate-c2-build-context-"))
    dockerfile = directory.join("tools/gate_c2/runner/Dockerfile")
    dockerfile.dirname.mkpath
    dockerfile.binwrite("FROM scratch\n")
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
    directory
  end

  def test_command_is_absolute_and_independent_of_current_working_directory
    context = materialize
    binding = AfterFour::GateC2::BuildContextBinding.new(context_root: context)

    commands = [Dir.pwd, Dir.tmpdir].map do |working_directory|
      Dir.chdir(working_directory) { binding.build_command(platform: "linux/arm64", tag: "synthetic:one") }
    end

    assert_equal commands.first, commands.last
    assert_equal context.realpath.to_s, commands.first.last
    file_index = commands.first.index("--file")
    assert_equal context.join("tools/gate_c2/runner/Dockerfile").realpath.to_s, commands.first.fetch(file_index + 1)
  ensure
    FileUtils.remove_entry(context) if context&.exist?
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
    FileUtils.remove_entry(context) if context&.exist?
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
    FileUtils.remove_entry(context) if context&.exist?
    FileUtils.remove_entry(external) if external&.exist?
  end

  def test_validates_request_identity_and_exact_canonical_command
    context = materialize
    binding = AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    request = {
      "source_commit" => "1" * 40,
      "source_manifest_sha256" => binding.identity.fetch("source_manifest_sha256"),
      "build_context_sha256" => Digest::SHA256.file(context.join("BUILD_CONTEXT_IDENTITY.json")).hexdigest,
      "platform" => "linux/arm64",
      "target_image_tag" => "synthetic:one"
    }
    request["build_command_template"] = binding.build_command_template(
      platform: request.fetch("platform"), tag: request.fetch("target_image_tag")
    )

    assert binding.validate_request!(request)
    refute request.fetch("build_command_template").join(" ").include?(context.to_s)
    request.fetch("build_command_template")[request.fetch("build_command_template").index("--file") + 1] = "/tmp/Dockerfile"
    assert_gate_failure("BUILD_REQUEST_COMMAND_INVALID") { binding.validate_request!(request) }
  ensure
    FileUtils.remove_entry(context) if context&.exist?
  end


  def test_rejects_modified_or_unlisted_context_inputs
    context = materialize
    context.join("source.txt").binwrite("modified\n")
    assert_gate_failure("BUILD_SOURCE_MANIFEST_INVALID") do
      AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    end

    FileUtils.remove_entry(context)
    context = materialize
    context.join("unlisted.txt").binwrite("escape\n")
    assert_gate_failure("BUILD_SOURCE_MANIFEST_INVALID") do
      AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    end
  ensure
    FileUtils.remove_entry(context) if context&.exist?
  end

  def test_build_authorization_entrypoint_rejects_core_decision_without_delegated_provenance
    context = materialize
    binding = AfterFour::GateC2::BuildContextBinding.new(context_root: context)
    request = {
      "request_id" => "SYNTHETIC-TEST-BUILD-1",
      "source_commit" => binding.identity.fetch("source_commit"),
      "source_manifest_sha256" => binding.identity.fetch("source_manifest_sha256"),
      "build_context_sha256" => Digest::SHA256.file(context.join("BUILD_CONTEXT_IDENTITY.json")).hexdigest,
      "platform" => "linux/arm64",
      "target_image_tag" => "synthetic:one"
    }
    request["build_command_template"] = binding.build_command_template(
      platform: request.fetch("platform"), tag: request.fetch("target_image_tag")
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
    FileUtils.remove_entry(context) if context&.exist?
    FileUtils.remove_entry(inputs) if inputs&.exist?
  end
end

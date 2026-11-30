# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "pathname"
require "tmpdir"

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))
require "after_four/gate_c2/host_controls"

module HostControlsTestSupport
  def write(path, bytes, mode: 0o644)
    pathname = Pathname(path)
    pathname.dirname.mkpath
    pathname.binwrite(bytes)
    pathname.chmod(mode)
  end

  def canonical_json(value)
    JSON.generate(value) + "\n"
  end
end

class Minitest::Test
  include HostControlsTestSupport
end

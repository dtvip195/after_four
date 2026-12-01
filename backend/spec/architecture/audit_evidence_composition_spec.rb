require "rails_helper"

RSpec.describe AuditEvidenceComposition do
  it "does not silently compose sensitive reads through the ordinary runtime pool" do
    expect { described_class.read_use_case }
      .to raise_error(ArgumentError, /missing keyword: :reader/)
    expect { described_class.export_use_case }
      .to raise_error(ArgumentError, /missing keyword: :reader/)
    expect { described_class.integrity_manifest_use_case }
      .to raise_error(ArgumentError, /missing keyword: :reader/)
  end

  it "rejects a reader that does not implement the Audit Application port" do
    expect { described_class.read_use_case(reader: Object.new) }
      .to raise_error(ArgumentError, /dedicated reader identity/)
  end
end

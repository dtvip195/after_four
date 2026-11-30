# frozen_string_literal: true

module AfterFour
  module GateC2
    class EvidenceSet
      NAME = /\A[A-Za-z0-9][A-Za-z0-9._-]{0,127}\z/

      attr_reader :base, :work, :finalized

      def initialize(base:, required:)
        @base = Pathname.new(base)
        reject!("EVIDENCE_BASE_SYMLINK") if @base.symlink?
        @base.mkpath
        @work = @base.join("work")
        @finalized = @base.join("finalized")
        reject!("EVIDENCE_ALREADY_FINALIZED") if @finalized.exist?
        reject!("EVIDENCE_WORK_EXISTS") if @work.exist?
        @work.mkdir(0o700)
        @required = required.sort.freeze
      end

      def write_json(name, value)
        write(name, JSON.generate(value) + "\n")
      end

      def write(name, bytes)
        reject!("EVIDENCE_OVERWRITE_REJECTED") if finalized.exist?
        path = path_for(name)
        reject!("EVIDENCE_OVERWRITE_REJECTED") if path.exist? || path.symlink?
        temporary = work.join(".#{name}.partial")
        temporary.binwrite(bytes)
        temporary.chmod(0o600)
        temporary.rename(path)
        path
      ensure
        temporary&.delete if temporary&.exist?
      end

      def path_for(name)
        reject!("EVIDENCE_NAME_INVALID") unless name.is_a?(String) && name.match?(NAME)
        work.join(name)
      end

      def finalize!
        reject!("EVIDENCE_ALREADY_FINALIZED") if finalized.exist?
        files = work.children
        reject!("EVIDENCE_SUBDIRECTORY_OR_SYMLINK") unless files.all? { |path| path.file? && !path.symlink? }
        names = files.map { |path| path.basename.to_s }.sort
        reject!("EVIDENCE_ARTIFACT_SET_INVALID") unless names == @required
        manifest = files.sort_by { |path| path.basename.to_s }.map do |path|
          "#{Digest::SHA256.file(path).hexdigest}  #{path.basename}\n"
        end.join
        write("MANIFEST.sha256", manifest)
        work.rename(finalized)
        finalized.children.each { |path| path.chmod(0o400) }
        finalized.chmod(0o500)
        finalized
      end

      private

      def reject!(code)
        raise Failure.new(code, "Gate C2 evidence set rejected", 50)
      end
    end
  end
end

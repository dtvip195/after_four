# frozen_string_literal: true

module AfterFour
  module GateC2
    class DatabaseInventory
      SHA256 = /\A[0-9a-f]{64}\z/
      EXECUTION_ID = /\A[a-z0-9][a-z0-9-]{0,63}\z/
      DATABASE_NAME = /\A[a-z][a-z0-9_]{0,62}\z/

      attr_reader :candidate_sha256, :manifest_sha256, :execution_id, :expires_at

      def initialize(candidate_sha256:, manifest_sha256:, execution_id:, databases:, expires_at:, leases: [], clock: Time)
        @candidate_sha256 = candidate_sha256
        @manifest_sha256 = manifest_sha256
        @execution_id = execution_id
        @expires_at = expires_at
        @databases = databases.dup.freeze
        @leases = leases.map(&:dup)
        @clock = clock
        validate!
      end

      def lease!(purpose:)
        reject!("DATABASE_INVENTORY_EXPIRED") unless @clock.now.utc < Time.iso8601(expires_at)
        reject!("DATABASE_LEASE_PURPOSE_INVALID") unless purpose.is_a?(String) && purpose.match?(EXECUTION_ID)
        reject!("DATABASE_LEASE_PURPOSE_REUSED") if @leases.any? { |lease| lease.fetch("purpose") == purpose }
        database = @databases.find { |name| @leases.none? { |lease| lease.fetch("database") == name } }
        reject!("DATABASE_POOL_EXHAUSTED") unless database
        @leases << {
          "purpose" => purpose,
          "database" => database,
          "sequence" => @leases.length + 1,
          "status" => "LEASED",
          "leased_at" => @clock.now.utc.iso8601
        }
        database
      end

      def release!(purpose:)
        lease = @leases.find { |entry| entry.fetch("purpose") == purpose }
        reject!("DATABASE_LEASE_NOT_FOUND") unless lease
        reject!("DATABASE_LEASE_ALREADY_RELEASED") unless lease.fetch("status") == "LEASED"
        lease["status"] = "RELEASED"
        lease["released_at"] = @clock.now.utc.iso8601
        true
      end

      def evidence
        {
          "candidate_sha256" => candidate_sha256,
          "manifest_sha256" => manifest_sha256,
          "execution_id" => execution_id,
          "expires_at" => expires_at,
          "databases" => @databases,
          "leases" => @leases
        }
      end

      def write(path)
        pathname = Pathname.new(path)
        reject!("DATABASE_INVENTORY_PATH_INVALID") if pathname.symlink?
        pathname.dirname.mkpath
        pathname.binwrite(JSON.generate(evidence) + "\n")
        pathname.chmod(0o600)
        path
      end

      private

      def validate!
        bindings = [ candidate_sha256, manifest_sha256 ]
        reject!("DATABASE_INVENTORY_BINDING_INVALID") unless bindings.all? { |value| value.is_a?(String) && value.match?(SHA256) }
        reject!("DATABASE_INVENTORY_BINDING_INVALID") unless execution_id.is_a?(String) && execution_id.match?(EXECUTION_ID)
        reject!("DATABASE_INVENTORY_EXPIRY_INVALID") unless valid_expiry?
        reject!("DATABASE_INVENTORY_EMPTY") if @databases.empty?
        reject!("DATABASE_INVENTORY_NAME_INVALID") unless @databases.all? { |name| name.is_a?(String) && name.match?(DATABASE_NAME) }
        reject!("DATABASE_INVENTORY_DUPLICATE") unless @databases.uniq.length == @databases.length
      end

      def valid_expiry?
        expires_at.is_a?(String) && Time.iso8601(expires_at).utc.iso8601 == expires_at
      rescue ArgumentError
        false
      end

      def reject!(code)
        raise Failure.new(code, "Gate C2 database inventory rejected", 20)
      end

      class FilePool
        def initialize(path:, candidate_sha256:, manifest_sha256:, execution_id:, clock: Time)
          @path = Pathname.new(path)
          @bindings = [ candidate_sha256, manifest_sha256, execution_id ]
          @clock = clock
        end

        def lease!(purpose:)
          update { |inventory| inventory.lease!(purpose: purpose) }
        end

        def release!(purpose:)
          update { |inventory| inventory.release!(purpose: purpose) }
        end

        private

        def update
          reject!("DATABASE_INVENTORY_PATH_INVALID") if @path.symlink? || !@path.file?
          @path.open(File::RDWR) do |file|
            file.flock(File::LOCK_EX)
            data = JSON.parse(file.read)
            verify_bindings!(data)
            inventory = DatabaseInventory.new(
              candidate_sha256: data.fetch("candidate_sha256"),
              manifest_sha256: data.fetch("manifest_sha256"),
              execution_id: data.fetch("execution_id"),
              expires_at: data.fetch("expires_at"),
              databases: data.fetch("databases"),
              leases: data.fetch("leases"),
              clock: @clock
            )
            result = yield inventory
            file.rewind
            file.write(JSON.generate(inventory.evidence) + "\n")
            file.truncate(file.pos)
            file.flush
            file.fsync
            result
          ensure
            file&.flock(File::LOCK_UN)
          end
        rescue JSON::ParserError, KeyError
          reject!("DATABASE_INVENTORY_JSON_INVALID")
        end

        def verify_bindings!(data)
          actual = data.values_at("candidate_sha256", "manifest_sha256", "execution_id")
          reject!("DATABASE_INVENTORY_BINDING_MISMATCH") unless actual == @bindings
        end

        def reject!(code)
          raise Failure.new(code, "Gate C2 database file inventory rejected", 20)
        end
      end
    end
  end
end

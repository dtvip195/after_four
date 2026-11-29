module Platform
  class DatabaseReadiness
    class EncodingMismatch < ActiveRecord::ActiveRecordError; end

    def self.call
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        encodings = connection.select_rows(
          "SELECT current_setting('server_encoding'), current_setting('client_encoding')"
        ).first

        raise EncodingMismatch, "database encoding invariant failed" unless encodings == [ "UTF8", "UTF8" ]

        true
      end
    end
  end
end

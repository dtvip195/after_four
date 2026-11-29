require "rails_helper"

RSpec.describe Platform::DatabaseReadiness do
  it "accepts only UTF8 server and client encodings on the checked connection" do
    connection = instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter)
    pool = instance_double(ActiveRecord::ConnectionAdapters::ConnectionPool)

    allow(ActiveRecord::Base).to receive(:connection_pool).and_return(pool)
    allow(pool).to receive(:with_connection).and_yield(connection)
    allow(connection).to receive(:select_rows).and_return([ [ "UTF8", "UTF8" ] ])

    expect(described_class.call).to be(true)
    expect(connection).to have_received(:select_rows).with(
      "SELECT current_setting('server_encoding'), current_setting('client_encoding')"
    )
  end

  it "fails closed when either encoding differs" do
    connection = instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter)
    pool = instance_double(ActiveRecord::ConnectionAdapters::ConnectionPool)

    allow(ActiveRecord::Base).to receive(:connection_pool).and_return(pool)
    allow(pool).to receive(:with_connection).and_yield(connection)
    allow(connection).to receive(:select_rows).and_return([ [ "UTF8", "LATIN1" ] ])

    expect { described_class.call }.to raise_error(Platform::DatabaseReadiness::EncodingMismatch)
  end
end

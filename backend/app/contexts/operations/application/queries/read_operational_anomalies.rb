module Operations
  module Application
    module Queries
      class ReadOperationalAnomalies
        Anomaly = Data.define(:kind, :label, :count, :actor_name)
        Snapshot = Data.define(
          :window_days, :since, :cancellations, :reprints, :expired_drafts, :cash_variances
        )

        def initialize(reader:)
          @reader = reader
        end

        def call(brand_id:, branch_id:, window_days: 7, include_cash: false)
          days = Integer(window_days)
          raise ArgumentError unless days.between?(1, 31)

          since = Time.current - days.days
          cancellation_rows = @reader.cancellations(brand_id:, branch_id:, since:)
          reprint_rows = @reader.reprints(brand_id:, branch_id:, since:)
          expired_rows = @reader.expired_drafts(branch_id:, since:)
          cash_rows = include_cash ? @reader.cash_variances(brand_id:, branch_id:, since:) : {}

          names = @reader.actor_names(
            brand_id:,
            actor_ids: [ cancellation_rows, reprint_rows, expired_rows, cash_rows ].flat_map(&:keys).uniq
          )
          Snapshot.new(
            window_days: days,
            since: since,
            cancellations: anomalies(cancellation_rows, "cancellations", "Yêu cầu hủy đơn bất thường", names),
            reprints: anomalies(reprint_rows, "reprints", "In lại chứng từ", names),
            expired_drafts: anomalies(expired_rows, "expired_drafts", "Đơn nháp hết hạn", names),
            cash_variances: anomalies(cash_rows, "cash_variances", "Chênh lệch tiền mặt", names)
          )
        end

        private

        def anomalies(rows, kind, label, names)
          rows.map do |actor_id, count|
            Anomaly.new(
              kind:,
              label:,
              count:,
              actor_name: names.fetch(actor_id.to_s, "Nhân sự trong ca")
            )
          end.sort_by { |anomaly| [ -anomaly.count, anomaly.actor_name ] }
        end
      end
    end
  end
end

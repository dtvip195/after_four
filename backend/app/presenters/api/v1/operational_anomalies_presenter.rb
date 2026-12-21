module Api
  module V1
    class OperationalAnomaliesPresenter
      class << self
        def render(snapshot)
          {
            window_days: snapshot.window_days,
            since: snapshot.since.iso8601,
            cancellations: render_anomalies(snapshot.cancellations),
            reprints: render_anomalies(snapshot.reprints),
            expired_drafts: render_anomalies(snapshot.expired_drafts),
            cash_variances: render_anomalies(snapshot.cash_variances)
          }
        end

        private

        def render_anomalies(values)
          values.map do |value|
            { kind: value.kind, label: value.label, count: value.count, actor_name: value.actor_name }
          end
        end
      end
    end
  end
end

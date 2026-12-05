abort("POS frontend E2E Preparation drain is forbidden in production") if Rails.env.production?

order_number = ARGV.fetch(0)
order = Orders::Infrastructure::Persistence::OrderRecord.find_by!(order_number:)
ticket_records = Preparation::Infrastructure::Persistence::PreparationTicketRecord
deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
drained = 0

until ticket_records.exists?(order_id: order.id)
  work_items = PreparationComposition.schedule_dispatch_intake_use_case.call(limit: 100)
  work_items.each do |work|
    ConsumePreparationDispatchOutboxJob.perform_now(
      work.outbox_event_id,
      work.attempt_id,
      work.lease_token
    )
    drained += 1
  end

  # Development can enqueue the scheduler without running a Solid Queue worker. If that
  # scheduler already claimed the lease, finish the exact claimed work instead of waiting
  # for lease expiry. This remains a test-only invocation of the normal consumer boundary.
  claimed = Preparation::Infrastructure::Persistence::DispatchAttemptRecord
    .where(status: "started", actor_type: "system")
    .where.not(lease_token: nil, outbox_event_id: nil)
  claimed.find_each do |attempt|
    next if work_items.any? { |work| work.attempt_id == attempt.id }

    ConsumePreparationDispatchOutboxJob.perform_now(
      attempt.outbox_event_id,
      attempt.id,
      attempt.lease_token
    )
    drained += 1
  end

  break if ticket_records.exists?(order_id: order.id)
  raise "Preparation dispatch did not become consumable before the E2E deadline" if
    Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

  sleep 0.05
end

puts "Drained #{drained} Preparation dispatches for #{order_number}"

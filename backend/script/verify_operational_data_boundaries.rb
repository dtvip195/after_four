# frozen_string_literal: true

schema = File.read(File.expand_path("../db/structure.sql", __dir__))
required_indexes = %w[
  ix_orders_branch_created_desc
  ix_orders_branch_status_created_desc
  ix_inventory_movements_branch_material_recorded_desc
]
missing = required_indexes.reject { |name| schema.include?("#{name}") }
abort("Thiếu index bounded: #{missing.join(', ')}") unless missing.empty?

partition_claims = schema.scan(/CREATE TABLE .* PARTITION OF|PARTITION BY/i)
if partition_claims.any?
  abort("Schema đã có partition nhưng runbook chưa được cập nhật; dừng verifier để tránh disposition sai.")
end

puts "Operational data boundaries verified: bounded indexes present; partition/RLS rollout remains explicitly pending."

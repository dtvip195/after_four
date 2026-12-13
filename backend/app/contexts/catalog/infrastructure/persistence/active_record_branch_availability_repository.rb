module Catalog
  module Infrastructure
    module Persistence
      class ActiveRecordBranchAvailabilityRepository
        include Application::Ports::BranchAvailabilityRepository
        Port = Application::Ports::BranchAvailabilityRepository

        def list(organization_id:, branch_id:)
          rows = BranchAssortmentRecord
            .joins("JOIN product_variants ON product_variants.id = catalog_branch_assortments.variant_id")
            .joins("JOIN products ON products.id = product_variants.product_id")
            .where(organization_id: organization_id, branch_id: branch_id, included: true)
            .order("products.name", "product_variants.name", "catalog_branch_assortments.id")
            .pluck(
              "catalog_branch_assortments.id", "catalog_branch_assortments.organization_id",
              "catalog_branch_assortments.branch_id", "catalog_branch_assortments.variant_id",
              "products.name", "product_variants.name",
              "catalog_branch_assortments.available", "catalog_branch_assortments.lock_version"
            )
          latest = latest_events(rows.map { |row| row[0] })
          rows.map { |row| snapshot(row, latest[row[0].to_s]) }
        end

        def find_event(branch_id:, idempotency_key:)
          record = BranchAvailabilityEventRecord.find_by(
            branch_id: branch_id, idempotency_key: idempotency_key
          )
          record && event(record)
        end

        private

        def latest_events(assortment_ids)
          return {} if assortment_ids.empty?

          BranchAvailabilityEventRecord
            .where(catalog_branch_assortment_id: assortment_ids)
            .order(:catalog_branch_assortment_id, occurred_at: :desc, id: :desc)
            .to_a
            .group_by { |record| record.catalog_branch_assortment_id.to_s }
            .transform_values(&:first)
        end

        def snapshot(row, latest)
          Port::Snapshot.new(
            assortment_id: row[0].to_s,
            organization_id: row[1].to_s,
            branch_id: row[2].to_s,
            variant_id: row[3].to_s,
            product_name: row[4],
            variant_name: row[5],
            available: row[6],
            version: row[7],
            last_reason: latest&.reason,
            expected_restored_at: latest&.expected_restored_at,
            changed_by_actor_id: latest&.actor_id&.to_s,
            changed_at: latest&.occurred_at
          )
        end

        def event(record)
          Port::Event.new(
            id: record.id.to_s,
            organization_id: record.organization_id.to_s,
            branch_id: record.branch_id.to_s,
            assortment_id: record.catalog_branch_assortment_id.to_s,
            variant_id: record.catalog_variant_id.to_s,
            previous_available: record.previous_available,
            available: record.available,
            reason: record.reason,
            expected_restored_at: record.expected_restored_at,
            actor_id: record.actor_id.to_s,
            idempotency_key: record.idempotency_key,
            occurred_at: record.occurred_at
          )
        end
      end
    end
  end
end

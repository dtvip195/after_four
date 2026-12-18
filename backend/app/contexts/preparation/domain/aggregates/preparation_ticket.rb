module Preparation
  module Domain
    module Aggregates
      class PreparationTicket
        STATUSES = %w[queued in_progress completed].freeze
        UUID_FORMAT = Entities::PreparationItem::UUID_FORMAT
        FINGERPRINT_FORMAT = /\A[0-9a-f]{64}\z/

        attr_reader :id, :dispatch_id, :order_id, :brand_id, :branch_id, :order_number,
          :service_channel, :table_reference, :order_created_at,
          :source_snapshot_fingerprint, :items, :status, :started_at, :completed_by_actor_id,
          :completed_at, :lock_version, :accepted_at, :created_at, :updated_at

        def self.queued(
          id:, dispatch_id:, order_id:, brand_id:, branch_id:, order_number:,
          service_channel: "takeaway", table_reference: nil,
          order_created_at:, source_snapshot_fingerprint:, items:, accepted_at:
        )
          new(
            id: id,
            dispatch_id: dispatch_id,
            order_id: order_id,
            brand_id: brand_id,
            branch_id: branch_id,
            order_number: order_number,
            service_channel: service_channel,
            table_reference: table_reference,
            order_created_at: order_created_at,
            source_snapshot_fingerprint: source_snapshot_fingerprint,
            items: items.map { |attributes| Entities::PreparationItem.queued(**attributes) },
            status: "queued",
            started_at: nil,
            completed_by_actor_id: nil,
            completed_at: nil,
            lock_version: 0,
            accepted_at: accepted_at,
            created_at: accepted_at,
            updated_at: accepted_at
          )
        end

        def initialize(
          id:, dispatch_id:, order_id:, brand_id:, branch_id:, order_number:,
          service_channel: "takeaway", table_reference: nil,
          order_created_at:, source_snapshot_fingerprint:, items:, status:, started_at:, completed_by_actor_id:,
          completed_at:, lock_version:, accepted_at:, created_at:, updated_at:
        )
          @id = uuid(id, "Preparation Ticket identity")
          @dispatch_id = uuid(dispatch_id, "Preparation Dispatch identity")
          @order_id = uuid(order_id, "Order identity")
          @brand_id = uuid(brand_id, "Brand identity")
          @branch_id = uuid(branch_id, "Branch identity")
          @order_number = required_text(order_number, "Preparation Ticket order number")
          location = ValueObjects::ServiceLocation.new(
            channel: service_channel,
            table_reference: table_reference
          )
          @service_channel = location.channel
          @table_reference = location.table_reference
          @order_created_at = required_time(order_created_at, "Order creation timestamp").utc
          fingerprint = source_snapshot_fingerprint.to_s
          unless fingerprint.match?(FINGERPRINT_FORMAT)
            raise ArgumentError, "Preparation Ticket source fingerprint is invalid"
          end
          @source_snapshot_fingerprint = fingerprint.freeze
          unless items.is_a?(Array) && !items.empty?
            raise ArgumentError, "Preparation Ticket requires at least one Item"
          end
          unless items.all? { |item| item.is_a?(Entities::PreparationItem) }
            raise ArgumentError, "Preparation Ticket Items are invalid"
          end
          source_ids = items.map(&:source_order_item_id)
          unless source_ids.uniq.length == source_ids.length
            raise ArgumentError, "Preparation Ticket source Order Items must be unique"
          end
          @items = items.dup.freeze
          raise ArgumentError, "Preparation Ticket status is invalid" unless STATUSES.include?(status)

          @status = status
          @started_at = started_at
          @completed_by_actor_id = optional_uuid(completed_by_actor_id, "Preparation Ticket completion actor")
          @completed_at = completed_at
          @lock_version = Integer(lock_version)
          raise ArgumentError, "Preparation Ticket lock version must be nonnegative" if @lock_version.negative?

          @accepted_at = required_time(accepted_at, "Preparation Ticket acceptance timestamp")
          @created_at = required_time(created_at, "Preparation Ticket creation timestamp")
          @updated_at = required_time(updated_at, "Preparation Ticket update timestamp")
          validate_lifecycle!
        end

        def start_item(item_id:, actor_id:, expected_version:, now:)
          ensure_version!(expected_version)
          ensure_not_completed!
          item = item_for!(item_id)
          item.start(actor_id: actor_id, now: now)
          if status == "queued"
            @status = "in_progress"
            @started_at = now
          end
          advance_version!(now)
          self
        end

        def complete_item(item_id:, actor_id:, expected_version:, now:)
          ensure_version!(expected_version)
          ensure_not_completed!
          item = item_for!(item_id)
          item.complete(actor_id: actor_id, now: now)
          advance_version!(now)
          self
        end

        def complete(actor_id:, expected_version:, now:)
          ensure_version!(expected_version)
          ensure_not_completed!
          unless status == "in_progress" && items.all? { |item| item.status == "completed" }
            raise Errors::RuleViolation.new(
              "preparation_items_incomplete",
              "Every Preparation Item must be completed first"
            )
          end

          @status = "completed"
          @completed_by_actor_id = uuid(actor_id, "Preparation Ticket completion actor")
          @completed_at = required_time(now, "Preparation Ticket completion timestamp")
          advance_version!(now)
          self
        end

        private

        def ensure_version!(expected_version)
          return if expected_version.is_a?(Integer) && expected_version == lock_version

          raise Errors::RuleViolation.new(
            "concurrent_modification",
            "Preparation Ticket version is stale",
            details: { current_version: lock_version }
          )
        end

        def ensure_not_completed!
          return unless status == "completed"

          raise Errors::RuleViolation.new(
            "invalid_state_transition",
            "Completed Preparation Ticket cannot be changed"
          )
        end

        def item_for!(item_id)
          canonical = uuid(item_id, "Preparation Item identity")
          items.find { |item| item.id == canonical } || raise(
            Errors::RuleViolation.new("resource_not_found", "Preparation Item was not found")
          )
        end

        def advance_version!(now)
          @updated_at = required_time(now, "Preparation Ticket update timestamp")
          @lock_version += 1
        end

        def uuid(value, label)
          canonical = value.to_s.downcase
          raise ArgumentError, "#{label} must be a UUID" unless canonical.match?(UUID_FORMAT)

          canonical.freeze
        end

        def optional_uuid(value, label)
          value.nil? ? nil : uuid(value, label)
        end

        def required_text(value, label)
          text = value.to_s.strip
          raise ArgumentError, "#{label} is required" if text.empty?

          text.freeze
        end

        def required_time(value, label)
          raise ArgumentError, "#{label} is required" unless value.is_a?(Time)

          value
        end

        def validate_lifecycle!
          completion_pair = completed_by_actor_id.nil? == completed_at.nil?
          raise ArgumentError, "Preparation Ticket completion evidence is incomplete" unless completion_pair

          valid = case status
          when "queued"
            started_at.nil? && completed_at.nil? && items.all? { |item| item.status == "queued" }
          when "in_progress"
            !started_at.nil? && completed_at.nil? && items.any? { |item| item.status != "queued" }
          when "completed"
            !started_at.nil? && !completed_at.nil? && items.all? { |item| item.status == "completed" }
          end
          raise ArgumentError, "Preparation Ticket lifecycle evidence is invalid" unless valid
        end
      end
    end
  end
end

module Preparation
  module Infrastructure
    module Persistence
      class ActiveRecordPreparationTicketRepository
        include Application::Ports::PreparationTicketRepository

        def initialize(mapper: PreparationTicketMapper.new)
          @mapper = mapper
          @locked_records = {}
        end

        def find_by_dispatch_id(dispatch_id)
          record = PreparationTicketRecord.includes(:preparation_item_records)
            .find_by(preparation_dispatch_id: dispatch_id.to_s)
          record && mapper.to_domain(record)
        end

        def add(ticket)
          PreparationTicketRecord.transaction do
            record = mapper.build_record(ticket)
            record.save!
            mapper.sync_items(ticket, record)
          end
          ticket
        end

        def lock(ticket_id)
          record = PreparationTicketRecord.lock.includes(:preparation_item_records).find(ticket_id.to_s)
          locked_records[record.id.to_s] = record
          mapper.to_domain(record)
        rescue ActiveRecord::RecordNotFound
          raise Application::Ports::PreparationTicketRepository::NotFound
        end

        def save(ticket)
          record = locked_records.fetch(ticket.id.to_s) do
            raise Application::Ports::PreparationTicketRepository::TicketNotLocked,
              "Preparation Ticket must be locked through this repository before it can be saved"
          end
          PreparationTicketRecord.transaction do
            mapper.apply(ticket, record).save!
            mapper.sync_items(ticket, record)
          end
          ticket
        end

        private

        attr_reader :mapper, :locked_records
      end
    end
  end
end

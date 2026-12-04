class AddPreparationTicketQueueReadIndex < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  UNFILTERED_INDEX_NAME = "index_preparation_tickets_on_branch_created_id"
  STATUS_INDEX_NAME = "index_preparation_tickets_on_branch_status_created_id"

  def up
    add_index :preparation_tickets,
      [ :branch_id, :created_at, :id ],
      name: UNFILTERED_INDEX_NAME,
      algorithm: :concurrently,
      if_not_exists: true
    add_index :preparation_tickets,
      [ :branch_id, :status, :created_at, :id ],
      name: STATUS_INDEX_NAME,
      algorithm: :concurrently,
      if_not_exists: true
  end

  def down
    remove_index :preparation_tickets,
      name: STATUS_INDEX_NAME,
      algorithm: :concurrently,
      if_exists: true
    remove_index :preparation_tickets,
      name: UNFILTERED_INDEX_NAME,
      algorithm: :concurrently,
      if_exists: true
  end
end

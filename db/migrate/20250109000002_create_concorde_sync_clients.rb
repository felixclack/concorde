class CreateConcordeSyncClients < ActiveRecord::Migration[8.0]
  def change
    create_table :concorde_sync_clients do |t|
      t.string :client_uuid, null: false
      t.bigint :last_synced_change_id
      t.datetime :last_seen_at
      t.string :user_id
      t.string :user_type
      t.json :metadata

      t.timestamps
    end

    add_index :concorde_sync_clients, :client_uuid, unique: true
    add_index :concorde_sync_clients, [:user_type, :user_id]
    add_index :concorde_sync_clients, :last_seen_at
  end
end
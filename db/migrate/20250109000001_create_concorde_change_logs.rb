class CreateConcordeChangeLogs < ActiveRecord::Migration[8.0]
  def change
    create_table :concorde_change_logs do |t|
      t.string :record_type, null: false
      t.string :record_id, null: false
      t.string :operation, null: false
      t.json :data, null: false
      t.string :client_id
      t.datetime :logical_timestamp, null: false
      t.integer :version, default: 1, null: false
      
      t.timestamps
    end

    add_index :concorde_change_logs, [:record_type, :record_id]
    add_index :concorde_change_logs, :logical_timestamp
    add_index :concorde_change_logs, :client_id
    add_index :concorde_change_logs, :created_at
  end
end
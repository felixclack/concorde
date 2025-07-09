require "test_helper"

module Concorde
  class SyncClientTest < ActiveSupport::TestCase
    setup do
      @sync_client = Concorde::SyncClient.new
    end
    
    test "should generate client_uuid on create" do
      assert_nil @sync_client.client_uuid
      @sync_client.save!
      assert_not_nil @sync_client.client_uuid
      assert_match /^[a-f0-9\-]+$/, @sync_client.client_uuid
    end
    
    test "should enforce unique client_uuid" do
      @sync_client.save!
      duplicate = Concorde::SyncClient.new(client_uuid: @sync_client.client_uuid)
      assert_not duplicate.valid?
      assert_includes duplicate.errors[:client_uuid], "has already been taken"
    end
    
    test "touch_last_seen updates last_seen_at" do
      @sync_client.save!
      original_time = 1.hour.ago
      @sync_client.update_column(:last_seen_at, original_time)
      
      @sync_client.touch_last_seen
      assert @sync_client.last_seen_at > original_time
    end
    
    test "active scope returns recently seen clients" do
      active_client = Concorde::SyncClient.create!(last_seen_at: 1.hour.ago)
      inactive_client = Concorde::SyncClient.create!(last_seen_at: 2.days.ago)
      
      active_clients = Concorde::SyncClient.active
      assert_includes active_clients, active_client
      assert_not_includes active_clients, inactive_client
    end
    
    test "pending_changes returns changes since last sync" do
      @sync_client.save!
      @sync_client.update!(last_synced_change_id: 5)
      
      # Create some change logs
      old_change = Concorde::ChangeLog.create!(
        id: 3,
        record_type: "Todo",
        record_id: "1",
        operation: "create",
        data: { title: "Old" }
      )
      
      new_change = Concorde::ChangeLog.create!(
        id: 7,
        record_type: "Todo",
        record_id: "2",
        operation: "create",
        data: { title: "New" }
      )
      
      pending = @sync_client.pending_changes
      assert_not_includes pending, old_change
      assert_includes pending, new_change
    end
    
    test "needs_full_sync? returns true when no last_synced_change_id" do
      @sync_client.save!
      assert @sync_client.needs_full_sync?
      
      @sync_client.update!(last_synced_change_id: 1)
      assert_not @sync_client.needs_full_sync?
    end
    
    test "mark_synced_up_to updates last_synced_change_id" do
      @sync_client.save!
      @sync_client.mark_synced_up_to(42)
      assert_equal 42, @sync_client.reload.last_synced_change_id
    end
  end
end
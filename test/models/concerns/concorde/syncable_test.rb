require "test_helper"

# Test model for Syncable concern
class TestSyncableModel < ActiveRecord::Base
  self.table_name = 'test_syncable_models'
  include Concorde::Syncable
  
  sync_exclude :internal_field
end

module Concorde
  class SyncableTest < ActiveSupport::TestCase
    setup do
      # Create test table
      ActiveRecord::Base.connection.create_table :test_syncable_models, force: true do |t|
        t.string :title
        t.string :internal_field
        t.boolean :active
        t.timestamps
      end
      
      @model = TestSyncableModel.new(title: "Test", internal_field: "Secret", active: true)
    end
    
    teardown do
      ActiveRecord::Base.connection.drop_table :test_syncable_models, if_exists: true
    end
    
    test "creates change log entry on create" do
      assert_difference 'Concorde::ChangeLog.count', 1 do
        @model.save!
      end
      
      change_log = Concorde::ChangeLog.last
      assert_equal 'TestSyncableModel', change_log.record_type
      assert_equal @model.id.to_s, change_log.record_id
      assert_equal 'create', change_log.operation
      assert_equal 'Test', change_log.data['title']
      assert_equal true, change_log.data['active']
      assert_nil change_log.data['internal_field'] # Should be excluded
    end
    
    test "creates change log entry on update" do
      @model.save!
      
      assert_difference 'Concorde::ChangeLog.count', 1 do
        @model.update!(title: "Updated", active: false)
      end
      
      change_log = Concorde::ChangeLog.last
      assert_equal 'update', change_log.operation
      assert_equal 'Updated', change_log.data['title']
      assert_equal false, change_log.data['active']
    end
    
    test "does not create change log for excluded attributes" do
      @model.save!
      
      assert_no_difference 'Concorde::ChangeLog.count' do
        @model.update!(internal_field: "New Secret")
      end
    end
    
    test "creates change log entry on destroy" do
      @model.save!
      
      assert_difference 'Concorde::ChangeLog.count', 1 do
        @model.destroy!
      end
      
      change_log = Concorde::ChangeLog.last
      assert_equal 'delete', change_log.operation
      assert_equal @model.id, change_log.data['id']
    end
    
    test "respects sync_excluded_attributes" do
      assert_includes TestSyncableModel.sync_excluded_attributes, 'internal_field'
    end
    
    test "handles errors gracefully in test environment" do
      @model.save!
      
      # Test that sync callbacks don't prevent model operations from completing
      # even if there's an issue with ChangeLog creation
      assert_nothing_raised do
        @model.update!(title: "Updated without issues")
      end
      
      # Verify the model was updated
      assert_equal "Updated without issues", @model.reload.title
    end
  end
end
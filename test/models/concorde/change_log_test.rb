require "test_helper"

module Concorde
  class ChangeLogTest < ActiveSupport::TestCase
    setup do
      @change_log = Concorde::ChangeLog.new(
        record_type: "Todo",
        record_id: "123",
        operation: "create",
        data: { title: "Test Todo", completed: false },
        logical_timestamp: Time.current
      )
    end
    
    test "should be valid with required attributes" do
      assert @change_log.valid?
    end
    
    test "should require record_type" do
      @change_log.record_type = nil
      assert_not @change_log.valid?
      assert_includes @change_log.errors[:record_type], "can't be blank"
    end
    
    test "should require record_id" do
      @change_log.record_id = nil
      assert_not @change_log.valid?
      assert_includes @change_log.errors[:record_id], "can't be blank"
    end
    
    test "should require valid operation" do
      @change_log.operation = "invalid"
      assert_not @change_log.valid?
      assert_includes @change_log.errors[:operation], "is not included in the list"
    end
    
    test "should accept valid operations" do
      %w[create update delete merge].each do |op|
        @change_log.operation = op
        assert @change_log.valid?, "Operation #{op} should be valid"
      end
    end
    
    test "should set logical_timestamp before validation" do
      change_log = Concorde::ChangeLog.new(
        record_type: "Todo",
        record_id: "123",
        operation: "create",
        data: { title: "Test" }
      )
      assert_nil change_log.logical_timestamp
      change_log.valid?
      assert_not_nil change_log.logical_timestamp
    end
    
    test "since scope returns changes after given id" do
      older = Concorde::ChangeLog.create!(
        record_type: "Todo",
        record_id: "1",
        operation: "create",
        data: { title: "Old" }
      )
      
      newer = Concorde::ChangeLog.create!(
        record_type: "Todo",
        record_id: "2",
        operation: "create",
        data: { title: "New" }
      )
      
      results = Concorde::ChangeLog.since(older.id)
      assert_equal 1, results.count
      assert_equal newer.id, results.first.id
    end
    
    test "for_record scope returns changes for specific record" do
      todo_change = Concorde::ChangeLog.create!(
        record_type: "Todo",
        record_id: "123",
        operation: "create",
        data: { title: "Todo" }
      )
      
      project_change = Concorde::ChangeLog.create!(
        record_type: "Project",
        record_id: "456",
        operation: "create",
        data: { name: "Project" }
      )
      
      results = Concorde::ChangeLog.for_record("Todo", "123")
      assert_equal 1, results.count
      assert_equal todo_change.id, results.first.id
    end
  end
end
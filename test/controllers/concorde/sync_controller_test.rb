require "test_helper"

module Concorde
  class SyncControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers
    
    setup do
      @sync_client = Concorde::SyncClient.create!
      @headers = { 'X-Concorde-Client-ID' => @sync_client.client_uuid }
    end
    
    test "pull endpoint returns changes since last sync" do
      # Create some change logs
      old_change = Concorde::ChangeLog.create!(
        record_type: "Todo",
        record_id: "1",
        operation: "create",
        data: { title: "Old Todo" }
      )
      
      new_change = Concorde::ChangeLog.create!(
        record_type: "Todo",
        record_id: "2",
        operation: "update",
        data: { title: "New Todo" }
      )
      
      get '/concorde/sync/pull', params: { since_id: old_change.id }, headers: @headers
      
      assert_response :success
      json = JSON.parse(response.body)
      
      assert_equal 1, json['changes'].length
      assert_equal new_change.id, json['changes'].first['id']
      assert_equal new_change.id, json['last_change_id']
      assert json['server_time'].present?
    end
    
    test "pull endpoint requires client ID" do
      get '/concorde/sync/pull', params: { since_id: 0 }
      
      assert_response :bad_request
      json = JSON.parse(response.body)
      assert_equal 'Client ID required', json['error']
    end
    
    test "push endpoint accepts valid mutations" do
      mutations = [
        {
          'client_mutation_id' => 'mut_123',
          'record_type' => 'Todo',
          'record_id' => '123',
          'operation' => 'create',
          'data' => { 'title' => 'New Todo' }
        }
      ]
      
      assert_difference 'Concorde::ChangeLog.count', 1 do
        post '/concorde/sync/push', params: { mutations: mutations }, headers: @headers, as: :json
      end
      
      assert_response :success
      json = JSON.parse(response.body)
      
      assert_equal 1, json['accepted'].length
      assert_equal 0, json['rejected'].length
      assert json['server_time'].present?
      
      # Check that sync client was updated
      @sync_client.reload
      assert @sync_client.last_seen_at > 1.minute.ago
    end
    
    test "push endpoint rejects invalid mutations" do
      mutations = [
        {
          'client_mutation_id' => 'mut_123',
          'record_type' => 'Todo',
          'record_id' => '123',
          'operation' => 'invalid_op',
          'data' => {}
        }
      ]
      
      assert_no_difference 'Concorde::ChangeLog.count' do
        post '/concorde/sync/push', params: { mutations: mutations }, headers: @headers, as: :json
      end
      
      assert_response :success
      json = JSON.parse(response.body)
      
      assert_equal 0, json['accepted'].length
      assert_equal 1, json['rejected'].length
      assert_equal 'mut_123', json['rejected'].first['client_mutation_id']
      assert json['rejected'].first['error'].present?
    end
    
    test "push endpoint handles mixed valid and invalid mutations" do
      mutations = [
        {
          'client_mutation_id' => 'mut_valid',
          'record_type' => 'Todo',
          'record_id' => '1',
          'operation' => 'create',
          'data' => { 'title' => 'Valid' }
        },
        {
          'client_mutation_id' => 'mut_invalid',
          'record_type' => 'Todo',
          'record_id' => '2',
          'operation' => 'invalid_op',
          'data' => {}
        }
      ]
      
      assert_difference 'Concorde::ChangeLog.count', 1 do
        post '/concorde/sync/push', params: { mutations: mutations }, headers: @headers, as: :json
      end
      
      assert_response :success
      json = JSON.parse(response.body)
      
      assert_equal 1, json['accepted'].length
      assert_equal 1, json['rejected'].length
    end
    
    test "push endpoint handles empty mutations array" do
      post '/concorde/sync/push', params: { mutations: [] }, headers: @headers, as: :json
      
      assert_response :success
      json = JSON.parse(response.body)
      
      assert_equal 0, json['accepted'].length
      assert_equal 0, json['rejected'].length
    end
  end
end
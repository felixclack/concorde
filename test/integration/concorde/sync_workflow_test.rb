require "test_helper"

module Concorde
  class SyncWorkflowTest < ActionDispatch::IntegrationTest
    setup do
      @client_uuid = SecureRandom.uuid
      @headers = { 'X-Concorde-Client-ID' => @client_uuid }
    end
    
    test "complete sync workflow - push and pull" do
      # Initial pull should return empty
      get "/concorde/sync/pull", params: { since_id: 0 }, headers: @headers
      assert_response :success
      
      initial_response = JSON.parse(response.body)
      assert_equal 0, initial_response['changes'].length
      assert_equal 0, initial_response['last_change_id']
      
      # Push a mutation
      mutations = [{
        'client_mutation_id' => 'test-mut-1',
        'record_type' => 'TestModel',
        'record_id' => '123',
        'operation' => 'create',
        'data' => { 'name' => 'Test Item', 'status' => 'active' }
      }]
      
      post "/concorde/sync/push", 
           params: { mutations: mutations }, 
           headers: @headers,
           as: :json
      assert_response :success
      
      push_response = JSON.parse(response.body)
      assert_equal 1, push_response['accepted'].length
      assert_equal 0, push_response['rejected'].length
      
      # Pull should now return the change
      get "/concorde/sync/pull", params: { since_id: 0 }, headers: @headers
      assert_response :success
      
      pull_response = JSON.parse(response.body)
      assert_equal 1, pull_response['changes'].length
      
      change = pull_response['changes'].first
      assert_equal 'TestModel', change['record_type']
      assert_equal '123', change['record_id']
      assert_equal 'create', change['operation']
      assert_equal({ 'name' => 'Test Item', 'status' => 'active' }, change['data'])
    end
    
    test "sync with multiple clients sees each other's changes" do
      client1_uuid = SecureRandom.uuid
      client2_uuid = SecureRandom.uuid
      
      # Client 1 pushes a change
      post "/concorde/sync/push",
           params: { 
             mutations: [{
               'client_mutation_id' => 'client1-mut-1',
               'record_type' => 'SharedModel',
               'record_id' => '456',
               'operation' => 'create',
               'data' => { 'created_by' => 'client1' }
             }]
           },
           headers: { 'X-Concorde-Client-ID' => client1_uuid },
           as: :json
      assert_response :success
      
      # Client 2 pulls and should see client 1's change
      get "/concorde/sync/pull", 
          params: { since_id: 0 }, 
          headers: { 'X-Concorde-Client-ID' => client2_uuid }
      assert_response :success
      
      response_data = JSON.parse(response.body)
      assert_equal 1, response_data['changes'].length
      assert_equal 'client1', response_data['changes'].first['data']['created_by']
    end
    
    test "pagination with since_id works correctly" do
      # Create multiple changes
      5.times do |i|
        ChangeLog.create!(
          record_type: 'TestModel',
          record_id: "item-#{i}",
          operation: 'create',
          data: { index: i },
          client_id: @client_uuid
        )
      end
      
      # Get all changes
      get "/concorde/sync/pull", params: { since_id: 0 }, headers: @headers
      assert_response :success
      
      all_changes = JSON.parse(response.body)
      assert_equal 5, all_changes['changes'].length
      
      # Get changes after the 3rd one
      third_change_id = all_changes['changes'][2]['id']
      get "/concorde/sync/pull", params: { since_id: third_change_id }, headers: @headers
      assert_response :success
      
      partial_changes = JSON.parse(response.body)
      assert_equal 2, partial_changes['changes'].length
      assert_equal 3, partial_changes['changes'][0]['data']['index']
      assert_equal 4, partial_changes['changes'][1]['data']['index']
    end
    
    test "invalid mutations are rejected with appropriate errors" do
      invalid_mutations = [
        {
          'client_mutation_id' => 'invalid-1',
          'record_type' => 'TestModel',
          'record_id' => '789',
          'operation' => 'invalid_operation',
          'data' => {}
        },
        {
          'client_mutation_id' => 'invalid-2',
          'record_type' => '',
          'record_id' => '790',
          'operation' => 'create',
          'data' => {}
        }
      ]
      
      post "/concorde/sync/push",
           params: { mutations: invalid_mutations },
           headers: @headers,
           as: :json
      assert_response :success
      
      response_data = JSON.parse(response.body)
      assert_equal 0, response_data['accepted'].length
      assert_equal 2, response_data['rejected'].length
      
      # Check rejection details
      assert_equal 'invalid-1', response_data['rejected'][0]['client_mutation_id']
      assert_equal 'invalid-2', response_data['rejected'][1]['client_mutation_id']
      assert response_data['rejected'][0]['error'].present?
      assert response_data['rejected'][1]['error'].present?
    end
    
    test "mixed valid and invalid mutations are handled correctly" do
      mutations = [
        {
          'client_mutation_id' => 'valid-1',
          'record_type' => 'TestModel',
          'record_id' => '100',
          'operation' => 'create',
          'data' => { 'valid' => true }
        },
        {
          'client_mutation_id' => 'invalid-1',
          'record_type' => 'TestModel',
          'record_id' => '101',
          'operation' => 'invalid_op',
          'data' => {}
        }
      ]
      
      post "/concorde/sync/push",
           params: { mutations: mutations },
           headers: @headers,
           as: :json
      assert_response :success
      
      response_data = JSON.parse(response.body)
      assert_equal 1, response_data['accepted'].length
      assert_equal 1, response_data['rejected'].length
      
      # Verify the valid mutation was saved
      assert_equal 1, ChangeLog.where(record_id: '100').count
      assert_equal 0, ChangeLog.where(record_id: '101').count
    end
    
    test "sync client tracks last seen timestamp" do
      # Make initial request
      get "/concorde/sync/pull", params: { since_id: 0 }, headers: @headers
      assert_response :success
      
      client = SyncClient.find_by(client_uuid: @client_uuid)
      initial_last_seen = client.last_seen_at
      
      # Wait a bit and make another request
      sleep 0.1
      post "/concorde/sync/push", 
           params: { mutations: [] }, 
           headers: @headers,
           as: :json
      assert_response :success
      
      client.reload
      assert_not_nil client.last_seen_at
      assert_not_nil initial_last_seen
      assert client.last_seen_at >= initial_last_seen
    end
    
    test "client ID can be provided via query parameter" do
      client_uuid = SecureRandom.uuid
      
      get "/concorde/sync/pull", params: { since_id: 0, client_id: client_uuid }
      assert_response :success
      
      assert SyncClient.exists?(client_uuid: client_uuid)
    end
    
    test "missing client ID returns bad request" do
      get "/concorde/sync/pull", params: { since_id: 0 }
      assert_response :bad_request
      
      response_data = JSON.parse(response.body)
      assert_equal 'Client ID required', response_data['error']
    end
    
    test "server_time is included in responses" do
      # Test pull endpoint
      get "/concorde/sync/pull", params: { since_id: 0 }, headers: @headers
      assert_response :success
      
      pull_response = JSON.parse(response.body)
      assert pull_response['server_time'].present?
      assert_nothing_raised { Time.parse(pull_response['server_time']) }
      
      # Test push endpoint
      post "/concorde/sync/push", 
           params: { mutations: [] }, 
           headers: @headers,
           as: :json
      assert_response :success
      
      push_response = JSON.parse(response.body)
      assert push_response['server_time'].present?
      assert_nothing_raised { Time.parse(push_response['server_time']) }
    end
    
    test "change log entries include all required fields" do
      mutation = {
        'client_mutation_id' => 'test-fields',
        'record_type' => 'TestModel',
        'record_id' => '999',
        'operation' => 'update',
        'data' => { 'field1' => 'value1', 'field2' => 'value2' }
      }
      
      post "/concorde/sync/push",
           params: { mutations: [mutation] },
           headers: @headers,
           as: :json
      assert_response :success
      
      # Verify stored change log
      change_log = ChangeLog.last
      assert_equal 'TestModel', change_log.record_type
      assert_equal '999', change_log.record_id
      assert_equal 'update', change_log.operation
      assert_equal({ 'field1' => 'value1', 'field2' => 'value2' }, change_log.data)
      assert_equal @client_uuid, change_log.client_id
      assert change_log.logical_timestamp.present?
      assert change_log.version.present?
    end
  end
end
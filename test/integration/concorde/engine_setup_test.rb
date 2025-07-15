require "test_helper"

module Concorde
  class EngineSetupTest < ActionDispatch::IntegrationTest
    test "engine is mounted at /concorde" do
      assert Rails.application.routes.url_helpers.respond_to?(:concorde_path)
      assert_equal "/concorde", Rails.application.routes.url_helpers.concorde_path
    end
    
    test "sync routes are available" do
      # Test pull endpoint
      get "/concorde/sync/pull", params: { since_id: 0 }, headers: { 'X-Concorde-Client-ID' => 'test-client' }
      assert_response :success
      
      # Test push endpoint  
      post "/concorde/sync/push", 
           params: { mutations: [] }, 
           headers: { 'X-Concorde-Client-ID' => 'test-client' },
           as: :json
      assert_response :success
    end
    
    test "engine isolates namespace properly" do
      assert_equal "Concorde", Concorde::Engine.railtie_name.delete_suffix("_engine").classify
      assert Concorde::Engine.isolated?
    end
    
    test "engine configuration is accessible" do
      assert_respond_to Concorde, :config
      assert_respond_to Concorde, :configure
      assert_instance_of Concorde::Configuration, Concorde.config
    end
    
    test "default configuration values are set" do
      config = Concorde.config
      
      assert_equal true, config.mount_default_routes
      assert_equal 30, config.mutation_log_retention_days
      assert_equal :asset_pipeline, config.client_sdk_delivery
      assert_nil config.authorization_adapter
      assert_equal :last_write_wins, config.default_conflict_resolution
    end
    
    test "configuration can be modified" do
      original_retention = Concorde.config.mutation_log_retention_days
      
      Concorde.configure do |config|
        config.mutation_log_retention_days = 60
      end
      
      assert_equal 60, Concorde.config.mutation_log_retention_days
      
      # Restore original value
      Concorde.config.mutation_log_retention_days = original_retention
    end
    
    test "database tables are created" do
      assert ActiveRecord::Base.connection.table_exists?('concorde_change_logs')
      assert ActiveRecord::Base.connection.table_exists?('concorde_sync_clients')
    end
    
    test "change_logs table has correct columns" do
      columns = ActiveRecord::Base.connection.columns('concorde_change_logs').map(&:name)
      
      expected_columns = %w[
        id record_type record_id operation data logical_timestamp 
        version client_id created_at updated_at
      ]
      
      expected_columns.each do |column|
        assert_includes columns, column, "Missing column: #{column}"
      end
    end
    
    test "sync_clients table has correct columns" do
      columns = ActiveRecord::Base.connection.columns('concorde_sync_clients').map(&:name)
      
      expected_columns = %w[
        id client_uuid user_id user_type last_synced_change_id 
        last_seen_at metadata created_at updated_at
      ]
      
      expected_columns.each do |column|
        assert_includes columns, column, "Missing column: #{column}"
      end
    end
    
    test "models are loaded and accessible" do
      assert_nothing_raised { Concorde::ChangeLog }
      assert_nothing_raised { Concorde::SyncClient }
      
      assert Concorde::ChangeLog < ActiveRecord::Base
      assert Concorde::SyncClient < ActiveRecord::Base
    end
    
    test "syncable concern is available" do
      assert_nothing_raised { Concorde::Syncable }
      
      # Create a test model with syncable
      test_model = Class.new(ActiveRecord::Base) do
        self.table_name = 'test_models'
        include Concorde::Syncable
      end
      
      assert test_model.respond_to?(:sync_exclude)
      assert test_model.respond_to?(:sync_excluded_attributes)
    end
    
    test "controllers are accessible" do
      assert_nothing_raised { Concorde::SyncController }
      assert Concorde::SyncController < Concorde::ApplicationController
    end
    
    test "sync channel is available" do
      assert_nothing_raised { Concorde::SyncChannel }
      assert Concorde::SyncChannel < ApplicationCable::Channel
    end
    
    test "javascript assets are configured for precompilation" do
      if Rails.application.config.respond_to?(:assets)
        assets = Rails.application.config.assets.precompile
        assert assets.any? { |asset| asset.to_s.include?('concorde/application.js') }
        assert assets.any? { |asset| asset.to_s.include?('concorde/application.css') }
      else
        skip "Asset pipeline not configured in test environment"
      end
    end
    
    test "engine does not configure solid adapters in test environment" do
      assert Rails.env.test?
      
      # These should not be set to solid adapters in test
      if Rails.application.config.respond_to?(:action_cable)
        assert_not_equal :solid_cable, Rails.application.config.action_cable.adapter
      end
      
      if Rails.application.config.respond_to?(:active_job)
        assert_not_equal :solid_queue, Rails.application.config.active_job.queue_adapter
      end
    end
    
    test "sync client creation and tracking" do
      client_uuid = SecureRandom.uuid
      
      assert_difference 'Concorde::SyncClient.count', 1 do
        get "/concorde/sync/pull", 
            params: { since_id: 0 }, 
            headers: { 'X-Concorde-Client-ID' => client_uuid }
      end
      
      client = Concorde::SyncClient.find_by(client_uuid: client_uuid)
      assert_not_nil client
      assert_not_nil client.last_seen_at
      assert client.last_seen_at > 1.minute.ago
    end
    
    test "concurrent requests with same client ID use same sync client" do
      client_uuid = SecureRandom.uuid
      
      # Make multiple requests
      3.times do
        get "/concorde/sync/pull", 
            params: { since_id: 0 }, 
            headers: { 'X-Concorde-Client-ID' => client_uuid }
        assert_response :success
      end
      
      # Should only have created one sync client
      assert_equal 1, Concorde::SyncClient.where(client_uuid: client_uuid).count
    end
    
    test "engine version is defined" do
      assert_nothing_raised { Concorde::VERSION }
      assert_match /\d+\.\d+\.\d+/, Concorde::VERSION
    end
  end
end
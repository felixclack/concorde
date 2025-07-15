module Concorde
  class SyncController < ApplicationController
    before_action :authenticate_client
    before_action :set_sync_client
    
    def pull
      last_sync_id = params[:since_id].to_i
      
      changes = ChangeLog.since(last_sync_id)
      changes = apply_user_scope(changes) if current_user.present?
      changes = changes.limit(1000) # Prevent huge responses
      
      # Update client's last sync
      @sync_client.touch_last_seen
      
      render json: {
        changes: changes.map { |change| serialize_change(change) },
        last_change_id: changes.last&.id || last_sync_id,
        server_time: Time.current.iso8601
      }
    end
    
    def push
      mutations = params[:mutations] || []
      accepted_mutations = []
      rejected_mutations = []
      
      ActiveRecord::Base.transaction do
        mutations.each do |mutation|
          result = process_mutation(mutation)
          if result[:success]
            accepted_mutations << result[:change_log]
          else
            rejected_mutations << { 
              client_mutation_id: mutation['client_mutation_id'],
              error: result[:error] 
            }
          end
        end
      end
      
      # Update client's last sync
      @sync_client.touch_last_seen
      
      # Broadcast sync notification
      broadcast_sync_notification if accepted_mutations.any?
      
      render json: {
        accepted: accepted_mutations.map { |cl| serialize_change(cl) },
        rejected: rejected_mutations,
        server_time: Time.current.iso8601
      }
    end
    
    private
    
    def authenticate_client
      # Override this in your application to implement authentication
      # For example:
      # authenticate_user! if defined?(authenticate_user!)
      
      if Concorde.config&.authorization_adapter
        result = Concorde.config.authorization_adapter.call(request)
        head :unauthorized unless result
      end
    end
    
    def set_sync_client
      client_uuid = request.headers['X-Concorde-Client-ID'] || params[:client_id]
      
      if client_uuid.present?
        @sync_client = SyncClient.find_or_create_by(client_uuid: client_uuid) do |client|
          client.user = current_user if respond_to?(:current_user) && current_user
          client.last_seen_at = Time.current
        end
        Thread.current[:concorde_sync_client_id] = client_uuid
      else
        render json: { error: 'Client ID required' }, status: :bad_request
      end
    end
    
    def apply_user_scope(changes)
      # Override this to filter changes based on user permissions
      # Default implementation: return all changes
      changes
    end
    
    def process_mutation(mutation)
      record_type = mutation['record_type']
      record_id = mutation['record_id']
      operation = mutation['operation']
      data = mutation['data']
      
      # Validate mutation
      return { success: false, error: 'Invalid mutation format' } unless valid_mutation?(mutation)
      
      # Check authorization
      if Concorde.config.on_push_receive
        begin
          Concorde.config.on_push_receive.call(mutation, current_user)
        rescue => e
          return { success: false, error: e.message }
        end
      end
      
      # Create change log entry
      change_log = ChangeLog.new(
        record_type: record_type,
        record_id: record_id,
        operation: operation,
        data: data,
        client_id: @sync_client.client_uuid
      )
      
      # Apply the mutation
      begin
        change_log.save!
        
        # Only apply to record if the model exists
        begin
          change_log.apply_to_record
        rescue NameError => e
          # Model doesn't exist, skip applying (useful for testing)
          Rails.logger.debug "Skipping apply_to_record: #{e.message}"
        end
        
        # Call mutation applied callback
        Concorde.config.on_mutation_applied&.call(change_log)
        
        { success: true, change_log: change_log }
      rescue ActiveRecord::RecordInvalid => e
        { success: false, error: e.message }
      rescue => e
        { success: false, error: "Failed to apply mutation: #{e.message}" }
      end
    end
    
    def valid_mutation?(mutation)
      mutation['record_type'].present? &&
        mutation['record_id'].present? &&
        mutation['operation'].present? &&
        ChangeLog::OPERATIONS.include?(mutation['operation'])
    end
    
    def serialize_change(change_log)
      {
        id: change_log.id,
        record_type: change_log.record_type,
        record_id: change_log.record_id,
        operation: change_log.operation,
        data: change_log.data,
        timestamp: change_log.logical_timestamp.iso8601,
        version: change_log.version
      }
    end
    
    def broadcast_sync_notification
      # This will be implemented with SolidCable
      ActionCable.server.broadcast(
        "concorde_sync_#{current_user&.id || 'global'}",
        { type: 'sync_update', timestamp: Time.current.iso8601 }
      )
    rescue => e
      Rails.logger.error "Failed to broadcast sync notification: #{e.message}"
    end
    
    def current_user
      # Override this or it will be provided by your authentication system
      nil
    end
  end
end
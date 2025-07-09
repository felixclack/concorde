module Concorde
  class SyncChannel < ApplicationCable::Channel
    def subscribed
      if current_user
        # Subscribe to user-specific updates
        stream_from "concorde_sync_#{current_user.id}"
        
        # Also subscribe to any shared data streams if needed
        current_user_groups.each do |group_id|
          stream_from "concorde_sync_group_#{group_id}"
        end
      else
        # For anonymous users or global data
        stream_from "concorde_sync_global"
      end
      
      # Track the client connection
      if params[:client_id].present?
        sync_client = SyncClient.find_by(client_uuid: params[:client_id])
        sync_client&.touch_last_seen
      end
    end
    
    def unsubscribed
      # Clean up when channel is unsubscribed
      stop_all_streams
    end
    
    # Client can request immediate sync check
    def request_sync(data)
      client_id = data['client_id']
      last_sync_id = data['last_sync_id'].to_i
      
      if client_id.present?
        sync_client = SyncClient.find_by(client_uuid: client_id)
        
        if sync_client && sync_client.pending_changes.exists?
          # Notify client to pull updates
          transmit({
            type: 'sync_available',
            last_change_id: ChangeLog.maximum(:id) || 0,
            timestamp: Time.current.iso8601
          })
        else
          transmit({
            type: 'sync_current',
            timestamp: Time.current.iso8601
          })
        end
      end
    end
    
    # Allow client to notify server of local changes
    def notify_push(data)
      # This is just a notification - actual push happens via HTTP
      # But we can broadcast to other clients of the same user
      if current_user
        ActionCable.server.broadcast(
          "concorde_sync_#{current_user.id}",
          {
            type: 'peer_update',
            from_client: data['client_id'],
            timestamp: Time.current.iso8601
          }
        )
      end
    end
    
    private
    
    def current_user
      # This should be implemented by the host application's ApplicationCable::Channel
      # It typically uses env['warden'].user or similar
      nil
    end
    
    def current_user_groups
      # Override this to return group IDs for shared data scenarios
      []
    end
  end
end
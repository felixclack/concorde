module Concorde
  module Syncable
    extend ActiveSupport::Concern
    
    included do
      after_create :log_create_mutation
      after_update :log_update_mutation
      after_destroy :log_destroy_mutation
      
      class_attribute :sync_excluded_attributes, default: []
      class_attribute :sync_conflict_resolution_strategy, default: :last_write_wins
    end
    
    class_methods do
      def sync_exclude(*attributes)
        self.sync_excluded_attributes += attributes.map(&:to_s)
      end
      
      def sync_conflict_strategy(strategy)
        self.sync_conflict_resolution_strategy = strategy
      end
    end
    
    private
    
    def log_create_mutation
      log_mutation('create', syncable_attributes)
    end
    
    def log_update_mutation
      return unless saved_changes.except('updated_at', 'created_at').any?
      
      changes_to_sync = saved_changes.except(*excluded_attributes_for_sync)
      return if changes_to_sync.empty?
      
      # Only log the new values for updates
      updated_attributes = changes_to_sync.transform_values(&:last)
      log_mutation('update', updated_attributes)
    end
    
    def log_destroy_mutation
      log_mutation('delete', { id: id })
    end
    
    def log_mutation(operation, data)
      Concorde::ChangeLog.create!(
        record_type: self.class.name,
        record_id: id.to_s,
        operation: operation,
        data: data,
        client_id: current_sync_client_id,
        logical_timestamp: Time.current,
        version: 1
      )
      
      # Trigger real-time sync notification if configured
      broadcast_sync_update if respond_to?(:broadcast_sync_update, true)
    rescue => e
      Rails.logger.error "Failed to log mutation: #{e.message}"
      raise if Rails.env.test?
    end
    
    def syncable_attributes
      attributes.except(*excluded_attributes_for_sync)
    end
    
    def excluded_attributes_for_sync
      %w[created_at updated_at] + self.class.sync_excluded_attributes
    end
    
    def current_sync_client_id
      # This can be overridden to provide the current client ID
      # For server-side changes, this will be nil
      Thread.current[:concorde_sync_client_id]
    end
    
    def broadcast_sync_update
      # This will be implemented when we add SolidCable integration
      # For now, it's a no-op that can be overridden
    end
  end
end
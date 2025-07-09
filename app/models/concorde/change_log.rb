module Concorde
  class ChangeLog < ApplicationRecord
    self.table_name = 'concorde_change_logs'
    
    OPERATIONS = %w[create update delete merge].freeze
    
    validates :record_type, presence: true
    validates :record_id, presence: true
    validates :operation, presence: true, inclusion: { in: OPERATIONS }
    validates :data, presence: true
    validates :logical_timestamp, presence: true
    
    belongs_to :sync_client, optional: true, foreign_key: :client_id, primary_key: :client_uuid
    
    scope :since, ->(change_id) { where('id > ?', change_id || 0) }
    scope :for_record, ->(type, id) { where(record_type: type, record_id: id) }
    scope :by_operation, ->(op) { where(operation: op) }
    
    before_validation :set_logical_timestamp
    
    def record
      return nil unless record_type.present? && record_id.present?
      record_type.constantize.find_by(id: record_id)
    rescue NameError, ActiveRecord::RecordNotFound
      nil
    end
    
    def apply_to_record
      case operation
      when 'create'
        apply_create
      when 'update'
        apply_update
      when 'delete'
        apply_delete
      when 'merge'
        apply_merge
      end
    end
    
    private
    
    def set_logical_timestamp
      self.logical_timestamp ||= Time.current
    end
    
    def apply_create
      return if record.present?
      
      klass = record_type.constantize
      attributes = data.is_a?(String) ? JSON.parse(data) : data
      klass.create!(attributes.merge(id: record_id))
    end
    
    def apply_update
      return unless record.present?
      
      attributes = data.is_a?(String) ? JSON.parse(data) : data
      record.update!(attributes)
    end
    
    def apply_delete
      return unless record.present?
      
      record.destroy!
    end
    
    def apply_merge
      # Custom merge logic - can be overridden based on conflict resolution rules
      return unless record.present?
      
      attributes = data.is_a?(String) ? JSON.parse(data) : data
      resolver = Concorde.config.conflict_resolver_for(record.class)
      
      if resolver
        merged_attributes = {}
        attributes.each do |field, new_value|
          field_resolver = Concorde.config.conflict_resolver_for(record.class, field)
          if field_resolver
            merged_attributes[field] = field_resolver.call(record.send(field), new_value)
          else
            # Default to last write wins based on logical timestamp
            merged_attributes[field] = new_value
          end
        end
        record.update!(merged_attributes)
      else
        record.update!(attributes)
      end
    end
  end
end
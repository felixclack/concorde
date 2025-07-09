module Concorde
  class SyncClient < ApplicationRecord
    self.table_name = 'concorde_sync_clients'
    
    validates :client_uuid, presence: true, uniqueness: true
    
    belongs_to :user, polymorphic: true, optional: true
    has_many :change_logs, foreign_key: :client_id, primary_key: :client_uuid
    
    scope :active, -> { where('last_seen_at > ?', 24.hours.ago) }
    scope :for_user, ->(user) { where(user: user) }
    
    before_validation :generate_client_uuid, on: :create
    
    def touch_last_seen
      update_column(:last_seen_at, Time.current)
    end
    
    def pending_changes
      ChangeLog.since(last_synced_change_id)
    end
    
    def mark_synced_up_to(change_id)
      update_column(:last_synced_change_id, change_id)
    end
    
    def needs_full_sync?
      last_synced_change_id.nil?
    end
    
    private
    
    def generate_client_uuid
      self.client_uuid ||= SecureRandom.uuid
    end
  end
end
Concorde.configure do |config|
  # Models to enable for sync
  # config.sync_models = [Todo, Project, Task]
  
  # Conflict resolution strategy
  # Default is :last_write_wins
  # config.default_conflict_resolution = :last_write_wins
  
  # Custom conflict resolution for specific models/fields
  # config.conflict_resolution_rules['Todo'] = {
  #   'title' => ->(old_value, new_value) { new_value.length > old_value.length ? new_value : old_value }
  # }
  
  # Authentication/Authorization adapter
  # config.authorization_adapter = ->(request) {
  #   # Return true if the request is authorized, false otherwise
  #   # Example: request.env['warden'].authenticated?
  #   true
  # }
  
  # Callbacks
  # config.on_conflict = ->(change_log) {
  #   Rails.logger.info "Conflict detected: #{change_log.inspect}"
  # }
  
  # config.on_push_receive = ->(mutation, user) {
  #   # Validate or authorize the mutation
  #   # Raise an exception to reject the mutation
  # }
  
  # config.on_mutation_applied = ->(change_log) {
  #   # Called after a mutation is successfully applied
  # }
  
  # Mount default routes (demo UI, mutation explorer)
  config.mount_default_routes = Rails.env.development?
  
  # Mutation log retention (days)
  config.mutation_log_retention_days = 30
  
  # Client SDK delivery method
  # :asset_pipeline - Serve via Rails asset pipeline
  # :npm - Expect developers to install via NPM
  config.client_sdk_delivery = :asset_pipeline
end
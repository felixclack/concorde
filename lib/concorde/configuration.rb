module Concorde
  class Configuration
    attr_accessor :sync_models,
                  :conflict_resolution_rules,
                  :on_conflict,
                  :on_push_receive,
                  :on_pull_send,
                  :on_mutation_applied,
                  :mount_default_routes,
                  :authorization_adapter,
                  :mutation_log_retention_days,
                  :client_sdk_delivery

    def initialize
      @sync_models = []
      @conflict_resolution_rules = {}
      @mount_default_routes = true
      @mutation_log_retention_days = 30
      @client_sdk_delivery = :asset_pipeline
      @authorization_adapter = nil
    end

    def default_conflict_resolution
      :last_write_wins
    end

    def conflict_resolver_for(model_class, field = nil)
      if field
        conflict_resolution_rules.dig(model_class.name, field.to_s)
      else
        conflict_resolution_rules[model_class.name]
      end
    end
  end
end
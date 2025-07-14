module Concorde
  class Engine < ::Rails::Engine
    isolate_namespace Concorde

    initializer "concorde.solid_stack_setup" do |app|
      # Only set up SolidCable and SolidQueue in non-test environments
      unless Rails.env.test?
        # Ensure SolidCable is used for ActionCable if not already configured
        app.config.action_cable.adapter = :solid_cable if app.config.respond_to?(:action_cable)
        
        # Ensure SolidQueue is used for ActiveJob if not already configured  
        app.config.active_job.queue_adapter = :solid_queue if app.config.respond_to?(:active_job)
      end
    end

    initializer "concorde.assets" do |app|
      if Rails.application.config.respond_to?(:assets)
        app.config.assets.precompile += %w[concorde/application.js concorde/application.css]
      end
    end

    initializer "concorde.load_app_instance_data" do |app|
      # Make the app instance available to the engine if needed
    end

    config.generators do |g|
      g.test_framework :test_unit
      g.fixture_replacement :factory_bot
      g.factory_bot dir: 'test/factories'
    end
  end
end

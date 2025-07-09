module Concorde
  module Generators
    class InstallGenerator < Rails::Generators::Base
      source_root File.expand_path('templates', __dir__)
      
      desc "Installs Concorde and generates necessary configuration files"
      
      def copy_initializer
        template "concorde.rb", "config/initializers/concorde.rb"
      end
      
      def copy_migrations
        rake "concorde:install:migrations"
      end
      
      def mount_engine
        route 'mount Concorde::Engine => "/concorde"'
      end
      
      def setup_javascript
        if using_importmap?
          say "Adding Concorde to importmap", :green
          append_to_file "config/importmap.rb" do
            <<~RUBY
              
              # Concorde sync engine
              pin "concorde", to: "concorde/index.js"
              pin_all_from "app/javascript/concorde", under: "concorde"
            RUBY
          end
        elsif using_webpacker?
          say "Please import Concorde in your application.js:", :yellow
          say '  import Concorde from "concorde"', :yellow
        else
          say "Please include Concorde JavaScript in your asset pipeline", :yellow
        end
      end
      
      def setup_action_cable
        if File.exist?("config/cable.yml")
          cable_config = File.read("config/cable.yml")
          unless cable_config.include?("solid_cable")
            say "Updating cable.yml to use solid_cable adapter", :green
            gsub_file "config/cable.yml", /adapter:\s*async/, "adapter: solid_cable"
            gsub_file "config/cable.yml", /adapter:\s*redis/, "adapter: solid_cable"
          end
        else
          copy_file "cable.yml", "config/cable.yml"
        end
      end
      
      def add_solid_gems
        gem_group :production do
          gem "solid_cable" unless gem_installed?("solid_cable")
          gem "solid_queue" unless gem_installed?("solid_queue")
        end
      end
      
      def create_example_model
        if yes?("Would you like to generate an example Todo model with sync enabled?")
          generate "model", "Todo title:string completed:boolean user:references"
          
          # Add Syncable concern to the model
          inject_into_file "app/models/todo.rb", after: "class Todo < ApplicationRecord\n" do
            "  include Concorde::Syncable\n"
          end
          
          # Create a simple controller
          generate "controller", "Todos index"
          
          # Update the view
          create_file "app/views/todos/index.html.erb", <<~ERB
            <div id="todos-app">
              <h1>Todos (Offline-First)</h1>
              
              <div id="sync-status">
                <span class="status-indicator">●</span>
                <span class="status-text">Connecting...</span>
              </div>
              
              <form id="new-todo-form">
                <input type="text" id="todo-title" placeholder="What needs to be done?" required>
                <button type="submit">Add Todo</button>
              </form>
              
              <ul id="todos-list">
                <!-- Todos will be rendered here -->
              </ul>
            </div>
            
            <script>
              // Initialize Concorde sync
              const concorde = new Concorde({
                apiUrl: '/concorde/sync',
                clientId: localStorage.getItem('concorde_client_id') || undefined,
                userId: '<%= current_user&.id %>'
              });
              
              // Save client ID for future sessions
              localStorage.setItem('concorde_client_id', concorde.config.clientId);
              
              // Start sync
              concorde.start().then(() => {
                console.log('Concorde sync started');
                updateSyncStatus();
                renderTodos();
              });
              
              // Update sync status indicator
              function updateSyncStatus() {
                const statusEl = document.getElementById('sync-status');
                const indicator = statusEl.querySelector('.status-indicator');
                const text = statusEl.querySelector('.status-text');
                
                if (concorde.isOnline) {
                  indicator.style.color = '#10b981';
                  text.textContent = concorde.isSyncing ? 'Syncing...' : 'Online';
                } else {
                  indicator.style.color = '#ef4444';
                  text.textContent = 'Offline';
                }
                
                if (concorde.pendingChanges > 0) {
                  text.textContent += ` (${concorde.pendingChanges} pending)`;
                }
              }
              
              // Render todos
              async function renderTodos() {
                const todos = await concorde.all('Todo');
                const list = document.getElementById('todos-list');
                
                list.innerHTML = todos.map(todo => `
                  <li data-id="${todo.id}">
                    <input type="checkbox" ${todo.completed ? 'checked' : ''} 
                           onchange="toggleTodo('${todo.id}', this.checked)">
                    <span class="${todo.completed ? 'completed' : ''}">${todo.title}</span>
                    <button onclick="deleteTodo('${todo.id}')">Delete</button>
                  </li>
                `).join('');
              }
              
              // Handle form submission
              document.getElementById('new-todo-form').addEventListener('submit', async (e) => {
                e.preventDefault();
                const input = document.getElementById('todo-title');
                
                await concorde.create('Todo', {
                  title: input.value,
                  completed: false,
                  user_id: '<%= current_user&.id %>'
                });
                
                input.value = '';
                renderTodos();
              });
              
              // Toggle todo completion
              window.toggleTodo = async (id, completed) => {
                await concorde.update('Todo', id, { completed });
                renderTodos();
              };
              
              // Delete todo
              window.deleteTodo = async (id) => {
                await concorde.delete('Todo', id);
                renderTodos();
              };
              
              // Listen for changes
              concorde.on('change', () => {
                renderTodos();
                updateSyncStatus();
              });
              
              concorde.on('sync', () => {
                updateSyncStatus();
              });
            </script>
            
            <style>
              #sync-status {
                position: fixed;
                top: 10px;
                right: 10px;
                display: flex;
                align-items: center;
                gap: 5px;
                background: white;
                padding: 5px 10px;
                border-radius: 5px;
                box-shadow: 0 2px 4px rgba(0,0,0,0.1);
              }
              
              .status-indicator {
                font-size: 12px;
              }
              
              .completed {
                text-decoration: line-through;
                opacity: 0.6;
              }
              
              #todos-list {
                list-style: none;
                padding: 0;
              }
              
              #todos-list li {
                padding: 10px;
                border-bottom: 1px solid #eee;
                display: flex;
                align-items: center;
                gap: 10px;
              }
              
              #todos-list span {
                flex: 1;
              }
            </style>
          ERB
          
          route 'resources :todos, only: [:index]'
        end
      end
      
      def display_post_install_message
        say "\n✅ Concorde has been successfully installed!", :green
        say "\nNext steps:", :yellow
        say "1. Run 'rails db:migrate' to create the sync tables"
        say "2. Add 'include Concorde::Syncable' to models you want to sync"
        say "3. Configure Concorde in config/initializers/concorde.rb"
        say "4. Start your Rails server and visit /todos to see the example" if File.exist?("app/models/todo.rb")
        say "\nFor more information, see the documentation at https://github.com/felixclack/concorde", :blue
      end
      
      private
      
      def using_importmap?
        File.exist?("config/importmap.rb")
      end
      
      def using_webpacker?
        File.exist?("config/webpacker.yml")
      end
      
      def gem_installed?(name)
        Gem.loaded_specs.key?(name)
      end
    end
  end
end
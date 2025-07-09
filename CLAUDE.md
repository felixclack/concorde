# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Development Commands

### Testing
- `bundle exec rake test` - Run the full test suite
- `bin/rails test` - Alternative test runner
- `bin/rails test test/models/concorde/specific_test.rb` - Run a specific test file

### Linting
- `bin/rubocop` - Run RuboCop for code style checking
- `bin/rubocop -a` - Auto-correct fixable offenses

### Building
- `bundle install` - Install dependencies
- `bundle exec rake build` - Build the gem

### Development
- `bin/rails console` - Rails console in the dummy app context
- `bin/rails server` - Run the dummy app server for manual testing

## Architecture

Concorde is an offline-first sync platform implemented as a Rails engine. It provides automatic data synchronization between clients and servers using CRDT principles.

### Key Structure
- **Engine Isolation**: The engine uses `isolate_namespace Concorde` to prevent naming conflicts
- **Module Namespace**: All code must be namespaced under `Concorde::`
- **Dummy App**: The `/test/dummy/` directory contains a minimal Rails app for testing the engine

### Core Components

#### Server-Side (Ruby)
- `/lib/concorde/engine.rb` - Engine configuration with SolidCable/SolidQueue setup
- `/lib/concorde/configuration.rb` - Configuration API for host apps
- `/app/models/concorde/change_log.rb` - Append-only mutation log
- `/app/models/concorde/sync_client.rb` - Client tracking and sync state
- `/app/models/concerns/concorde/syncable.rb` - Concern for host models to enable sync
- `/app/controllers/concorde/sync_controller.rb` - Push/pull API endpoints
- `/app/channels/concorde/sync_channel.rb` - WebSocket channel for real-time notifications

#### Client-Side (JavaScript)
- `/app/javascript/concorde/index.js` - Main client SDK entry point
- `/app/javascript/concorde/local_store.js` - IndexedDB persistence layer
- `/app/javascript/concorde/sync_queue.js` - Mutation queue management
- `/app/javascript/concorde/sync.js` - Sync protocol implementation
- `/app/javascript/concorde/connection_manager.js` - WebSocket connection handling

#### Database Schema
- `concorde_change_logs` - Stores all mutations with CRDT metadata
- `concorde_sync_clients` - Tracks client devices and sync state

### Sync Protocol
1. **Push**: Client sends pending mutations to `/concorde/sync/push`
2. **Pull**: Client fetches changes from `/concorde/sync/pull?since_id=X`
3. **Real-time**: SolidCable broadcasts notifications when data changes
4. **Conflict Resolution**: Last-write-wins by default, configurable per model/field

### Development Workflow
1. Add new functionality within the `Concorde` namespace
2. Test using the dummy app in `/test/dummy/`
3. Write tests in `/test/concorde/`
4. Update both server (Ruby) and client (JS) components as needed

### Important Implementation Details
- Uses Rails 8's SolidCable (database-backed ActionCable) for WebSockets
- Uses Rails 8's SolidQueue (database-backed ActiveJob) for background jobs
- Client SDK uses IndexedDB for offline storage
- Mutations are applied optimistically on the client
- Server maintains authoritative state in the change log
- Supports multi-tab synchronization via BroadcastChannel API

### Testing Approach
- Unit tests for models and concerns
- Integration tests for sync endpoints
- Test helpers simulate offline/online scenarios
- Dummy app can be used for manual testing

### Important Notes
- This gem requires Rails >= 8.0.2
- Uses SQLite for the test dummy app
- Follows rubocop-rails-omakase style guide
- Currently at version 0.1.0
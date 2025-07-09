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

This is a Rails engine gem that provides isolated functionality to be mounted in Rails applications.

### Key Structure
- **Engine Isolation**: The engine uses `isolate_namespace Concorde` to prevent naming conflicts
- **Module Namespace**: All code must be namespaced under `Concorde::`
- **Dummy App**: The `/test/dummy/` directory contains a minimal Rails app for testing the engine

### Core Components
- `/lib/concorde/engine.rb` - Engine configuration and initialization
- `/app/controllers/concorde/application_controller.rb` - Base controller for all engine controllers
- `/app/models/concorde/application_record.rb` - Base model for all engine models

### Development Workflow
1. Add new functionality within the `Concorde` namespace
2. Test using the dummy app in `/test/dummy/`
3. Write tests in `/test/concorde/`
4. Use Rails generators with `--mountable` flag when adding components

### Important Notes
- This gem requires Rails >= 8.0.2
- Uses SQLite for the test dummy app
- Follows rubocop-rails-omakase style guide
- Currently at version 0.1.0
module Concorde
  module ApplicationCable
    class Connection < ActionCable::Connection::Base
      # Engine-specific connection base class
      # This will typically delegate to the host app's connection setup
    end
  end
end
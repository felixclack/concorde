module Concorde
  module ApplicationCable
    class Channel < ActionCable::Channel::Base
      # Engine-specific channel base class
      # Inherits from the host app's ApplicationCable::Channel if available
    end
  end
end
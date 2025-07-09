require "concorde/version"
require "concorde/engine"
require "concorde/configuration"

module Concorde
  class << self
    attr_accessor :configuration

    def configure
      self.configuration ||= Configuration.new
      yield(configuration) if block_given?
    end

    def config
      configuration || configure
    end
  end
end

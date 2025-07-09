require_relative "lib/concorde/version"

Gem::Specification.new do |spec|
  spec.name        = "concorde"
  spec.version     = Concorde::VERSION
  spec.authors     = [ "Felix Clack" ]
  spec.email       = [ "felixclack@gmail.com" ]
  spec.homepage    = "https://github.com/felixclack/concorde"
  spec.summary     = "Offline-first sync platform for Rails 8 applications"
  spec.description = "A Rails engine that provides offline-first data synchronization using CRDT principles, leveraging Rails 8's Solid Stack (SolidCable and SolidQueue) for real-time updates and background processing."
  spec.license     = "MIT"

  # Prevent pushing this gem to RubyGems.org. To allow pushes either set the "allowed_push_host"
  # to allow pushing to a single host or delete this section to allow pushing to any host.
  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/felixclack/concorde"
  spec.metadata["changelog_uri"] = "https://github.com/felixclack/concorde/blob/main/CHANGELOG.md"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]
  end

  spec.add_dependency "rails", ">= 8.0.2"
end

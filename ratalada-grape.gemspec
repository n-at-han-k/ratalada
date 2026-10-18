# frozen_string_literal: true

require_relative "lib/ratalada/grape/version"
require_relative "lib/ratalada/version"

Gem::Specification.new do |spec|
  spec.name = "ratalada-grape"
  spec.version = Ratalada::Grape::VERSION
  spec.authors = ["Nathan K"]
  spec.email = ["nathankidd@hey.com"]

  spec.summary = "Grape frontend adapter for ratalada."

  spec.description = <<~DESC
    Swaps ratalada's built-in router for a Grape DSL: require this and the
    Server.run block is class-evaluated into an anonymous Grape::API.
  DESC

  spec.homepage = "https://github.com/n-at-han-k/ratalada"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["documentation_uri"] = spec.homepage
  spec.metadata["rubygems_mfa_required"] = "true"

  # Shares the lib/ tree; ships only the Grape adapter file.
  spec.files = %w[
    lib/ratalada/grape.rb
    lib/ratalada/grape/version.rb
    LICENSE
  ]
  spec.require_paths = ["lib"]

  # Derived: this adapter tracks the core beside it in-repo.
  # Writing the major out strands every adapter on each bump.
  spec.add_dependency "ratalada", "~> #{Ratalada::VERSION.split(".").first}.0"
  spec.add_dependency "grape", "~> 3.2"

  spec.add_development_dependency "rspec", "~> 3.13"
  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "lefthook", "~> 2.1"
end

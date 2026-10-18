# frozen_string_literal: true

require "ratalada/sinatra"

require_relative "../file_based"

module Ratalada
  module Contrib
    module Router
      module FileBased
        # Teaches Sinatra `route_prefix`.
        module SinatraAdapter
          # Expo spelling, kept to the pattern: Sinatra cannot spell `[user-id]`.
          # `:user-id` reads as capture `user` then literal `-id`, routing nowhere.
          SPELLING = {placeholder: "[%s]", catch_all: "[...%s]"}.freeze

          def route_spelling = SPELLING

          # Gives each route file a Sinatra subclass, chained as middleware.
          #
          # @parameter parent [Class] the app the subclasses mount on.
          # @parameter map [Hash] route prefix => the files under it.
          # @returns [void]
          def mount_files(parent, map)
            map.each do |prefix, paths|
              child = Class.new(::Sinatra::Base)
              child.route_prefix = prefix
              paths.each { |path| child.class_eval(File.read(path), path, 1) }

              parent.use(child)
            end
          end

          def route(verb, path, options = {}, &block)
            unless route_prefix.to_s.empty?
              path = Mustermann.new(FileBased.join(route_prefix, path), type: :expo)
            end

            super(
              verb,
              path,
              options,
              &block
            )
          end
        end
      end
    end
  end
end

class Sinatra::Base # rubocop:disable Style/ClassAndModuleChildren
  set :route_prefix, ""

  class << self
    prepend Ratalada::Contrib::Router::FileBased::SinatraAdapter
  end
end

# frozen_string_literal: true

# Loads adapter specs only when the gem is bundled.
module Adapter
  @available = {}

  class << self
    def load(path)
      @available[path] = try_require(path)
    end

    def available?(path) = @available.fetch(path, false)

    private

      # Requires the adapter, and puts the default router back.
      def try_require(path)
        require path
        # Requiring an adapter sets Ratalada.frontend as a side effect.
        Ratalada.config.frontend = Ratalada::Frontends::Routes
        true
      rescue LoadError
        false
      end
  end
end

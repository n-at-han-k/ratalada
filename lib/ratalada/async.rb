# frozen_string_literal: true

require "async/http/server"
require "async/http/endpoint"
require "protocol/http"
require "protocol/url"
require_relative "protocol_http_ext"
require_relative "../ratalada"

module Ratalada
  module Frontends
    # Frontends::Routes, in Protocol::HTTP terms.
    module ProtocolRoutes
      # Tells the async backend to skip the rack adapter.
      #
      # @returns [Boolean] false.
      def self.rack? = false

      # The router block, with the no-op #close a delegate needs.
      #
      # @parameter block [Proc] the Server.run body.
      # @returns [App] the frontend app.
      def self.build(block) = App.new(::Protocol::HTTP::Middleware.for(&block))

      class App < ::Protocol::HTTP::Middleware
        # Hands the router the server's own request, unwrapped.
        #
        # @parameter request [Protocol::HTTP::Request] the request as it arrived.
        # @returns [Object] the handler's response.
        def call(request)
          begin
            handler = super
          rescue NoMatchingPatternError
            handler = nil
          end
          respond(handler, request)
        end

        private

          # A callable handler is called; anything else is the response.
          #
          # @parameter handler [Object] the router's return value.
          # @parameter request [Protocol::HTTP::Request] the current request.
          # @returns [Protocol::HTTP::Response] the response.
          def respond(handler, request)
            case handler
            when nil
              ::Protocol::HTTP::Response[404, { "content-type" => "text/plain" }, ["not found"]]
            when String
              ::Protocol::HTTP::Response[200, { "content-type" => "text/plain" }, [handler]]
            # A body handed back as-is: an echo or proxy, unbuffered.
            when ::Protocol::HTTP::Body::Readable
              ::Protocol::HTTP::Response[200, {}, handler]
            when Array
              status, headers, body = handler
              ::Protocol::HTTP::Response[status, headers, body.is_a?(String) ? [body] : body]
            else
              if handler.respond_to?(:call)
                respond(handler.call(request), request)
              else
                handler
              end
            end
          end
      end
    end
  end

  module Backends
    # Falcon's server on its own, in this process.
    module AsyncHTTP
      module_function

      def run(app, host:, port:, count: 1)
        if count > 1
          warn "ratalada: async backend ignores count: (single process — use ratalada/falcon)"
        end

        endpoint = ::Async::HTTP::Endpoint.parse("http://#{host}:#{port}")
        server = ::Async::HTTP::Server.new(adapt(app), endpoint)

        warn "ratalada: async listening on http://#{host}:#{port}"
        # #run wraps itself in Async{}, blocking on the accept loop.
        server.run
      rescue Interrupt
        # clean shutdown
      end

      # Wraps a rack frontend in Protocol::Rack::Adapter; others pass through.
      #
      # @parameter app [Object] the built app.
      # @returns [Object] the adapted app.
      def adapt(app)
        if Ratalada.rack_frontend?
          # Required here rather than at the top: a Protocol frontend -- which is what
          # this backend installs over the default -- never touches the adapter, so
          # requiring it on load pulls protocol-rack in for nothing.
          require "protocol/rack/adapter"

          ::Protocol::Rack::Adapter.new(app)
        else
          app
        end
      end
    end
  end

  config.backend = Backends::AsyncHTTP

  # Only the default is replaced, so a required frontend wins.
  if config.frontend == Frontends::Routes
    config.frontend = Frontends::ProtocolRoutes
  end
end

# frozen_string_literal: true

Adapter.load("ratalada/async")

# Async::HTTP::Server speaks Protocol::HTTP, so the adapter only pays when translating.
# The frontend decides; all but ProtocolRoutes are rack.
RSpec.describe Ratalada::Backends::AsyncHTTP, adapter: "ratalada/async" do
  let(:app) { ->(_message) { nil } }

  # Reloading is how the examples below see the side effects.
  # It sets config.backend too, which leaks; put both back.
  around do |example|
    frontend = Ratalada.config.frontend
    backend = Ratalada.config.backend
    example.run
  ensure
    Ratalada.config.frontend = frontend
    Ratalada.config.backend = backend
  end

  describe ".adapt" do
    it "hands a Protocol::HTTP frontend's app to the server whole" do
      Ratalada.config.frontend = Ratalada::Frontends::ProtocolRoutes

      expect(described_class.adapt(app)).to be(app)
    end

    it "wraps the rack router" do
      Ratalada.config.frontend = Ratalada::Frontends::Routes

      expect(described_class.adapt(app)).to be_a(Protocol::Rack::Adapter::Generic)
    end

    # Sinatra, Grape, Hanami and Roda never declare; rack is assumed.
    it "wraps a frontend that says nothing about rack" do
      Ratalada.config.frontend = Module.new { def self.build(block) = block }

      expect(described_class.adapt(app)).to be_a(Protocol::Rack::Adapter::Generic)
    end
  end

  # Requiring the backend installs the frontend, with no further setup.
  describe "the frontend it installs" do
    it "replaces the default rack router" do
      Ratalada.config.frontend = Ratalada::Frontends::Routes
      load "ratalada/async.rb"

      expect(Ratalada.config.frontend).to be(Ratalada::Frontends::ProtocolRoutes)
    end

    it "leaves a frontend that was explicitly required alone" do
      explicit = Module.new { def self.build(block) = block }
      Ratalada.config.frontend = explicit
      load "ratalada/async.rb"

      expect(Ratalada.config.frontend).to be(explicit)
    end
  end

  # Why this backend is not Backends::Async.
  # That name shadows the async gem for the whole namespace.
  # `Async::Service` in Backends::Falcon then resolved to the sibling, breaking it.
  # Only wrong at the point of use, so nothing notices.
  it "does not take the name the async gem uses" do
    expect(Ratalada::Backends.const_defined?(:Async, false)).to be(false)
    expect(described_class.name).to eq("Ratalada::Backends::AsyncHTTP")
  end

  it "leaves the falcon backend's Async:: references rooted at ::" do
    source = File.read(File.expand_path("../lib/ratalada/falcon.rb", __dir__))
    code = source.lines.grep_v(/^\s*#/).join

    expect(code.scan(/(?<![:\w.])Async::/))
      .to be_empty, "lib/ratalada/falcon.rb must write ::Async::, so a sibling named Async cannot shadow it"
  end

  # Server.use here is Protocol::HTTP middleware: new(delegate), call(request).
  # The same contract rack chains, so nothing sits in between.
  describe "Server.use" do
    # Native: sees the request, and the response, in Protocol::HTTP terms.
    tagger = Class.new(Protocol::HTTP::Middleware) do
      def call(request)
        super.tap do |response|
          response.headers["x-native"] = request.path
        end
      end
    end

    before { Ratalada.config.frontend = Ratalada::Frontends::ProtocolRoutes }

    # Reads the one value from a header Array.
    def header(response, name) = Array(response.headers[name]).first

    def run_stack(stack)
      app = stack.to_app(proc { |_request| "ok" })
      app.call(Protocol::HTTP::Request["GET", "/where"])
    end

    it "chains Protocol::HTTP middleware with no adapter" do
      response = run_stack(Ratalada::Server.use(tagger))

      expect(header(response, "x-native")).to eq("/where")
      expect(response.body.join).to eq("ok")
    end

    # First use is outermost, so the outer sees the inner.
    it "keeps the first use outermost" do
      order = []
      outer = Class.new(Protocol::HTTP::Middleware) do
        define_method(:call) do |request|
          order << :outer_in
          super(request).tap { order << :outer_out }
        end
      end
      inner = Class.new(Protocol::HTTP::Middleware) do
        define_method(:call) do |request|
          order << :inner_in
          super(request).tap { order << :inner_out }
        end
      end
      run_stack(Ratalada::Server.use(outer).use(inner))

      expect(order).to eq([:outer_in, :inner_in, :inner_out, :outer_out])
    end

    # Middleware#close walks the chain; the router is the bottom.
    # A chain that raises there takes the server down.
    it "closes cleanly down the whole chain" do
      app = Ratalada::Server.use(tagger).use(tagger).to_app(proc { "ok" })

      expect { app.close }.not_to raise_error
    end
  end
end

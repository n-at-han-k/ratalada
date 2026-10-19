# frozen_string_literal: true

require "rack"

require "ratalada/contrib/inertia"

RSpec.describe Ratalada::Contrib::Inertia do
  it "registers its settings with defaults" do
    expect(Ratalada.config).to have_attributes(
      inertia_version:         "1",
      inertia_layout:          :layout,
      inertia_encrypt_history: false,
      inertia_csrf_protection: true,
      inertia_share_blocks:    [],
    )
  end

  it "makes its settings configurable" do
    Ratalada.configure do |config|
      config.inertia_version = "abc123"
      config.inertia_encrypt_history = true
    end

    expect(Ratalada.config.inertia_version).to eq("abc123")
    expect(Ratalada.config.inertia_encrypt_history).to be(true)
  end

  describe ".share" do
    it "appends blocks to the config" do
      block = proc { { user: "nathan" } }

      described_class.share(&block)

      expect(Ratalada.config.inertia_share_blocks).to eq([block])
    end

    it "requires a block" do
      expect { described_class.share }.to raise_error(ArgumentError)
    end
  end

  describe ".share_props" do
    it "is an alias of .share" do
      block = proc { { user: "nathan" } }

      described_class.share_props(&block)

      expect(Ratalada.config.inertia_share_blocks).to eq([block])
    end
  end

  describe ".current_version" do
    it "stringifies the setting" do
      expect(described_class.current_version).to eq("1")
    end

    it "stringifies a callable setting's result" do
      Ratalada.configure { |config| config.inertia_version = -> { 42 } }

      expect(described_class.current_version).to eq("42")
    end
  end

  describe Ratalada::Contrib::Inertia::Response do
    # THE ONE PLACE THE inertia_rails API IS CALLED: #to_h hands PropsResolver an
    # evaluator built with `scroll_intent:`. 3.23 dropped the keyword arguments on
    # PropEvaluator#initialize, so every render raised ArgumentError -- and nothing
    # in this suite built a page object, so the bump looked clean. The gemspec pins
    # `~> 3.22.0`; this is what that pin protects.
    subject(:response) do
      described_class.new(
        component: "index",
        props:     {title: "hello", count: -> { 2 }},
        request:   Rack::Request.new(env_for("GET", "/dash")),
        context:   Object.new,
        version:   "1",
      )
    end

    it "resolves its props into a page object" do
      expect(response.to_h).to include(
        component: "index",
        props:     {title: "hello", count: 2},
        url:       "/dash",
        version:   "1",
      )
    end

    it "resolves the props an inertia_rails prop class carries" do
      deferred = described_class.new(
        component: "index",
        props:     {slow: Ratalada::Contrib::Inertia.defer { "later" }},
        request:   Rack::Request.new(env_for("GET", "/dash")),
        context:   Object.new,
        version:   "1",
      )

      expect(deferred.to_h).to include(deferredProps: {"default" => ["slow"]})
    end
  end

  describe Ratalada::Contrib::Inertia::Middleware do
    subject(:middleware) { described_class.new(->(_env) { [200, {}, []] }) }

    it "defaults its version to the config" do
      expect(middleware.send(:current_version)).to eq("1")

      Ratalada.configure { |config| config.inertia_version = "abc123" }

      expect(middleware.send(:current_version)).to eq("abc123")
    end
  end
end

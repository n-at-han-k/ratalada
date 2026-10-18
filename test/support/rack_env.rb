# frozen_string_literal: true

# One rack env builder for the whole suite.
module RackEnv
  def env_for(verb, path, query: "", body: "")
    {
      "REQUEST_METHOD" => verb,
      "SCRIPT_NAME"    => "",
      "PATH_INFO"      => path,
      "QUERY_STRING"   => query,
      "rack.input"     => StringIO.new(body),
    }
  end

  # Tags the response, proving the middleware wrapped the route.
  def header_tagging_middleware(tag)
    Class.new do
      define_method(:initialize) { |app| @app = app }
      define_method(:call) do |env|
        status, headers, body = @app.call(env)
        headers["X-Middleware"] = tag
        [status, headers, body]
      end
    end
  end

  # Records its name in env["tags"]: outermost first.
  def env_tagging_middleware(name)
    Class.new do
      define_method(:initialize) { |app| @app = app }
      define_method(:call) do |env|
        (env["tags"] ||= []) << name
        @app.call(env)
      end
    end
  end

  # Counts its own instantiations: built at boot, not per request.
  def counting_middleware(counter)
    Class.new do
      define_method(:initialize) do |app|
        counter.count!
        @app = app
      end
      def call(env) = @app.call(env)
    end
  end

  def instantiation_counter
    Class.new do
      def self.count = @count ||= 0
      def self.count! = @count = count + 1
    end
  end
end

# frozen_string_literal: true

require "socket"
require "ratalada/falcon"
require "async"
require "async/http/client"
require "async/http/endpoint"

# The rest of the suite calls apps in-process.
# That says nothing about a connection held open.
# This boots falcon for real and reads over a socket.
# It proves chunks reach the client as they are produced.
# And that a parked request does not block another.
RSpec.describe "streaming over falcon" do
  STEPS = 3
  GAP = 0.1

  # An SSE body: #each yields chunks, sleep parks the fiber.
  class Events
    def each
      STEPS.times do |i|
        sleep(GAP)
        yield "data: tick #{i}\n\n"
      end
    end
  end

  let(:port) { free_port }
  let(:endpoint) { Async::HTTP::Endpoint.parse("http://127.0.0.1:#{port}") }

  before do
    # Force the memo before forking: `let` is lazy.
    # A child evaluating it would bind a different port.
    bound = port

    @pid = fork do
      $stderr.reopen(File::NULL, "w")

      Server.run(host: "127.0.0.1", port: bound) do |request|
        case request
        in ["GET", "/events"] then [200, { "content-type" => "text/event-stream" }, Events.new]
        in ["GET", "/ping"]   then "pong"
        end
      end
    end

    wait_until_listening
  end

  after do
    Process.kill("TERM", @pid)
    Process.wait(@pid)
  end

  it "delivers chunks as they are produced without blocking other requests" do
    ticks = []
    ponged_at = nil
    pong_body = nil

    Async do
      client = Async::HTTP::Client.new(endpoint)

      streaming = Async do
        response = client.get("/events")
        response.each { |chunk| ticks << [chunk, elapsed] }
        response.close
      end

      # Mid-stream, over its own connection.
      # The sleeping SSE fiber must not delay this.
      sleep(GAP * 1.5)
      pong_body = Async::HTTP::Client.new(endpoint).get("/ping").read
      ponged_at = elapsed

      streaming.wait
      client.close
    end

    expect(pong_body).to eq("pong")
    expect(ticks.map(&:first))
      .to eq(["data: tick 0\n\n", "data: tick 1\n\n", "data: tick 2\n\n"])

    # Buffered-until-close would land every chunk at the same instant.
    # Each must show up a gap after the one before.
    ticks.each_cons(2) do |(_, before), (_, after)|
      expect(after - before)
        .to be >= (GAP * 0.8), "chunks arrived in a batch: #{ticks.inspect}"
    end

    expect(ponged_at).to be < ticks.last.last, "/ping waited on the open stream"
  end

  private

    def elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    def free_port
      TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    end

    def wait_until_listening(timeout: 10)
      deadline = elapsed + timeout

      begin
        TCPSocket.new("127.0.0.1", port).close
      rescue SystemCallError
        if elapsed > deadline
          raise "falcon never came up on #{port}"
        end

        sleep(0.05)
        retry
      end
    end
end

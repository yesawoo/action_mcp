# frozen_string_literal: true

require "test_helper"

module ActionMCP
  # A newer MCP client speaking a protocol/method vocabulary this server
  # version doesn't know about yet (e.g. a speculative capability probe like
  # "server/discover", or an MCP-Protocol-Version header for a spec revision
  # released after this gem) must not be able to break the server. The
  # transport should degrade to a normal JSON-RPC "method not found" error
  # instead of a hard transport-level failure, so that a future MCP spec
  # release never regresses an already-deployed server.
  #
  # Regression coverage for: https://github.com/seuros/action_mcp/issues/XXX
  class UnrecognizedMethodForwardCompatibilityTest < ActionDispatch::IntegrationTest
    include SessionFixtureHelper
    fixtures :action_mcp_sessions

    def app
      ActionMCP::Engine
    end

    test "an unrecognized method on a brand-new connection returns a JSON-RPC method-not-found error, not a transport error" do
      # No Mcp-Session-Id header (this is the very first request on the
      # connection) and an MCP-Protocol-Version header from a spec revision
      # this server doesn't implement -- exactly what a forward-looking
      # client's pre-initialize capability probe looks like in the wild.
      post "/",
           headers: {
             "CONTENT_TYPE" => "application/json",
             "ACCEPT" => "application/json, text/event-stream",
             "MCP-Protocol-Version" => "2026-07-28"
           },
           params: {
             jsonrpc: "2.0",
             id: "discover-1",
             method: "server/discover",
             params: {}
           }.to_json

      assert_response :ok
      body = response.parsed_body
      assert_equal "discover-1", body["id"]
      assert_not_nil body["error"], "should be a JSON-RPC error, not a successful result"
      assert_equal(-32_601, body["error"]["code"], "should be JSON-RPC 'Method not found', not a protocol-version/session error")
      assert_match(/method not found/i, body["error"]["message"])
      assert_no_match(/protocol-version/i, body["error"]["message"])
      assert_no_match(/mcp-session-id/i, body["error"]["message"])
    end

    test "an unrecognized method is rejected gracefully even with a fully valid session and header" do
      session = ActionMCP::Server.session_store.create_session(
        action_mcp_sessions(:step1_session).id,
        session_payload_from_fixture(action_mcp_sessions(:step1_session))
      )

      post "/",
           headers: {
             "CONTENT_TYPE" => "application/json",
             "ACCEPT" => "application/json, text/event-stream",
             "Mcp-Session-Id" => session.id,
             "MCP-Protocol-Version" => session.protocol_version
           },
           params: {
             jsonrpc: "2.0",
             id: "discover-2",
             method: "server/discover",
             params: {}
           }.to_json

      assert_response :ok
      body = response.parsed_body
      assert_equal "discover-2", body["id"]
      assert_equal(-32_601, body["error"]["code"])
    end

    test "a recognized method without a session still requires Mcp-Session-Id (no regression)" do
      post "/",
           headers: {
             "CONTENT_TYPE" => "application/json",
             "ACCEPT" => "application/json, text/event-stream"
           },
           params: {
             jsonrpc: "2.0",
             id: "list-1",
             method: "tools/list"
           }.to_json

      assert_response :bad_request
      assert_match(/Mcp-Session-Id/i, response.parsed_body.dig("error", "message"))
    end

    test "a recognized method with an unsupported MCP-Protocol-Version header is still rejected (no regression)" do
      session = ActionMCP::Server.session_store.create_session(
        action_mcp_sessions(:step1_session).id,
        session_payload_from_fixture(action_mcp_sessions(:step1_session))
      )

      post "/",
           headers: {
             "CONTENT_TYPE" => "application/json",
             "ACCEPT" => "application/json, text/event-stream",
             "Mcp-Session-Id" => session.id,
             "MCP-Protocol-Version" => "2024-01-01"
           },
           params: {
             jsonrpc: "2.0",
             id: "list-2",
             method: "tools/list"
           }.to_json

      assert_response :bad_request
      assert_match(/Unsupported MCP-Protocol-Version/i, response.parsed_body.dig("error", "message"))
    end
  end
end

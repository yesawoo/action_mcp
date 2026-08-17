# frozen_string_literal: true

module ActionMCP
  class JsonRpcHandlerBase
    module Methods
      # Common methods
      PING = "ping"

      # Server methods
      INITIALIZE = "initialize"
      COMPLETION_COMPLETE = "completion/complete"

      # Resource methods
      RESOURCES_LIST = "resources/list"
      RESOURCES_TEMPLATES_LIST = "resources/templates/list"
      RESOURCES_READ = "resources/read"
      RESOURCES_SUBSCRIBE = "resources/subscribe"
      RESOURCES_UNSUBSCRIBE = "resources/unsubscribe"

      # Prompt methods
      PROMPTS_GET = "prompts/get"
      PROMPTS_LIST = "prompts/list"

      # Tool methods
      TOOLS_LIST = "tools/list"
      TOOLS_CALL = "tools/call"

      # Logging methods
      LOGGING_SET_LEVEL = "logging/setLevel"

      # Notification methods
      NOTIFICATIONS_INITIALIZED = "notifications/initialized"
      NOTIFICATIONS_CANCELLED = "notifications/cancelled"
      NOTIFICATIONS_PROGRESS = "notifications/progress"
      NOTIFICATIONS_ROOTS_LIST_CHANGED = "notifications/roots/list_changed"

      # Elicitation methods
      ELICITATION_CREATE = "elicitation/create"

      # Task methods (MCP 2025-11-25)
      TASKS_GET = "tasks/get"
      TASKS_RESULT = "tasks/result"
      TASKS_LIST = "tasks/list"
      TASKS_CANCEL = "tasks/cancel"

      # Task notifications
      NOTIFICATIONS_TASKS_STATUS = "notifications/tasks/status"

      # Top-level method names this server has a handler for. Kept in sync
      # with Server::JsonRpcHandler#route_to_handler's dispatch table -- used
      # by ApplicationController to recognize (and gracefully reject, instead
      # of gating on session/protocol-version prerequisites) requests for
      # methods this server doesn't implement, such as a newer or
      # speculative client capability probe.
      KNOWN = [
        PING, INITIALIZE, COMPLETION_COMPLETE,
        RESOURCES_LIST, RESOURCES_TEMPLATES_LIST, RESOURCES_READ, RESOURCES_SUBSCRIBE, RESOURCES_UNSUBSCRIBE,
        PROMPTS_GET, PROMPTS_LIST,
        TOOLS_LIST, TOOLS_CALL,
        LOGGING_SET_LEVEL,
        NOTIFICATIONS_INITIALIZED, NOTIFICATIONS_CANCELLED, NOTIFICATIONS_PROGRESS, NOTIFICATIONS_ROOTS_LIST_CHANGED,
        ELICITATION_CREATE,
        TASKS_GET, TASKS_RESULT, TASKS_LIST, TASKS_CANCEL,
        NOTIFICATIONS_TASKS_STATUS
      ].freeze

      # Prefix patterns route_to_handler dispatches by regex rather than an
      # exact Methods constant (e.g. future resources/*, tools/*, etc.).
      KNOWN_PREFIXES = [ %r{^prompts/}, %r{^resources/}, %r{^tools/}, %r{^tasks/} ].freeze

      # @param method_name [String, nil]
      # @return [Boolean] whether this server has a dispatch handler for the
      #   given top-level JSON-RPC method name.
      def self.recognized?(method_name)
        return false unless method_name.is_a?(String)

        KNOWN.include?(method_name) || KNOWN_PREFIXES.any? { |pattern| method_name.match?(pattern) }
      end
    end

    delegate :initialize!, :initialized?, to: :transport
    delegate :write, :read, to: :transport
    attr_reader :transport

    # @param transport [ActionMCP::TransportHandler]
    def initialize(transport)
      @transport = transport
    end

    # Process a request object.
    # @param request [JSON_RPC::Request, JSON_RPC::Notification, JSON_RPC::Response]
    def call(request)
      raise NotImplementedError, "Subclasses must implement call"
    end

    protected

    # Handle common methods for both client and server
    # @param rpc_method [String]
    # @param id [String, Integer]
    # @param params [Hash]
    # @return [JSON_RPC::Response, nil] Response if handled, nil otherwise
    def handle_common_methods(rpc_method, id, params)
      case rpc_method
      when Methods::PING
        transport.send_pong(id)
        # In return mode, get the response that was just created
        transport.messaging_mode == :return ? transport.get_last_response : true
      end
    end

    # Process notification methods
    def process_notifications(rpc_method, params)
      case rpc_method
      when Methods::NOTIFICATIONS_CANCELLED
        transport.receive_cancelled_notification(params)
      when Methods::NOTIFICATIONS_PROGRESS
        transport.receive_progress_notification(params)
      when Methods::NOTIFICATIONS_TASKS_STATUS
        transport.receive_task_status_notification(params)
      else
        Rails.logger.warn("Unknown notifications method: #{rpc_method}")
      end
    end
  end
end

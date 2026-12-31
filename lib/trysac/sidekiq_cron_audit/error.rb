# frozen_string_literal: true

module Trysac
  module SidekiqCronAudit
    # Base class of every error raised by this library.
    class Error < ArgumentError
      # Longest message kept, in characters.
      MAX_MESSAGE = 200

      # @return [String] stable machine-readable code
      attr_reader :code

      # @param message [String] human readable message (clipped to 200 characters)
      # @param code [String] stable machine-readable code
      def initialize(message = "sidekiq-cron-audit error", code: "error")
        super(message.to_s[0, MAX_MESSAGE])
        @code = code
      end
    end

    # Raised when the schedule is not valid YAML or not a mapping of tasks.
    class ParseError < Error
      # @param message [String] human readable message
      def initialize(message = "invalid schedule")
        super(message, code: "parse_error")
      end
    end

    # Raised when an input exceeds a size, count or depth limit.
    class LimitError < Error
      # @param message [String] human readable message
      def initialize(message = "limit exceeded")
        super(message, code: "limit_exceeded")
      end
    end

    # Raised when an argument has the wrong type or value, or a file cannot be read.
    class InputError < Error
      # @param message [String] human readable message
      def initialize(message = "invalid input")
        super(message, code: "invalid_input")
      end
    end
  end
end

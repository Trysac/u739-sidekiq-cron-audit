# frozen_string_literal: true

module Trysac
  module SidekiqCronAudit
    # One finding of an audit. `kind` is one of duplicate, missing-class, invalid-cron, invalid-entry,
    # duplicate-key, dst-skip, dst-repeat, crowded, drift or missed. `message` is the detail, `tasks` the
    # task names involved and `lines` the YAML lines (duplicate-key only).
    Problem = Data.define(:kind, :message, :tasks, :lines) do
      # @param kind [String] the kind of finding
      # @param message [String] the detail
      # @param tasks [Array<String>] task names involved
      # @param lines [Array<Integer>] one-based YAML lines
      def initialize(kind:, message:, tasks: [], lines: [])
        super(kind: kind, message: message, tasks: tasks.dup.freeze, lines: lines.dup.freeze)
      end

      # @return [String] the kind followed by the detail, e.g. `missed 11:00:00`
      def to_s
        "#{kind} #{message}"
      end
    end
  end
end

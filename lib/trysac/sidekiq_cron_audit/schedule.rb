# frozen_string_literal: true

require "fugit"

module Trysac
  module SidekiqCronAudit
    # Cron parsing and run computation on top of Fugit; the same library Sidekiq::Cron uses.
    module Schedule
      # Fixed date from which schedules are compared.
      EPOCH = Time.utc(2026, 1, 1).freeze
      # Number of runs compared to decide that two schedules are the same.
      SIGNATURE_RUNS = 100
      # Longest cron expression accepted, in characters.
      MAX_EXPRESSION_LENGTH = 200

      # Parses a cron expression.
      #
      # @param expression [Object] the expression, optionally followed by a time zone
      # @return [Fugit::Cron, nil] the cron, or nil when it is invalid or never runs
      def self.parse(expression)
        return nil unless usable?(expression)

        cron = parse_in_utc(expression)
        return nil unless cron

        cron.next_time(EPOCH)
        cron
      rescue StandardError
        nil
      end

      # Parses an expression; one without a time zone is read in UTC, never in the zone of the machine,
      # so that the same file gives the same report everywhere.
      #
      # @param expression [String] the expression, optionally followed by a time zone
      # @return [Fugit::Cron, nil] the cron, or nil when Fugit rejects it
      def self.parse_in_utc(expression)
        cron = Fugit.parse_cron(expression)
        return cron if cron.nil? || cron.zone

        Fugit.parse_cron("#{expression} UTC") || Fugit.parse_cron("#{cron.to_cron_s} UTC")
      end

      # Epoch seconds of the first 100 runs after the fixed date: two crons with the same signature
      # are the same schedule.
      #
      # @param cron [Fugit::Cron] a parsed cron
      # @return [Array<Integer>] the signature
      def self.signature(cron)
        occurrences(cron, EPOCH, Float::INFINITY, SIGNATURE_RUNS)
      end

      # Runs strictly after `from` and up to `limit`.
      #
      # @param cron [Fugit::Cron] a parsed cron
      # @param from [Time] start, excluded
      # @param limit [Numeric] last epoch second included
      # @param cap [Integer] most runs returned
      # @return [Array<Integer>] epoch seconds
      def self.occurrences(cron, from, limit, cap)
        found = []
        cursor = from
        while found.size < cap
          cursor = cron.next_time(cursor)
          break if cursor.to_i > limit

          found << cursor.to_i
        end
        found
      end

      def self.usable?(expression)
        expression.is_a?(String) && !expression.strip.empty? && expression.length <= MAX_EXPRESSION_LENGTH
      end

      private_class_method :usable?
    end
  end
end

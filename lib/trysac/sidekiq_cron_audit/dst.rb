# frozen_string_literal: true

require "fugit"

module Trysac
  module SidekiqCronAudit
    # Finds daylight saving traps: a run that falls in a skipped hour or in a repeated hour.
    module Dst
      # Length of the examined window after `now`, in seconds.
      WINDOW = 366 * 86_400
      # Longest clock jump examined, in seconds.
      MAX_SPAN = 86_400

      # @param name [String] task name
      # @param expression [String] cron expression, with the time zone as last field
      # @param now [Time] start of the window, given by the caller
      # @return [Array<Problem>] dst-skip and dst-repeat problems; empty without a time zone
      #   and for a task that runs in every hour
      def self.problems(name, expression, now)
        tokens = expression.to_s.split
        return [] if tokens.size < 6 || !tokens.last.match?("[A-Za-z]")

        zone = EtOrbi.get_tzone(tokens.last)
        naive = Schedule.parse_in_utc(tokens[0...-1].join(" "))
        return [] unless zone && skips_hours?(naive)

        transitions(zone, now).filter_map { |transition| transition_problem(name, naive, transition) }
      end

      # A task that runs in every hour of the day also runs around the clock change, so it is no trap.
      def self.skips_hours?(cron)
        hours = cron&.hours
        !hours.nil? && hours.uniq.size < 24
      end

      def self.transitions(zone, now)
        from = Time.at(now.to_i).utc
        zone.transitions_up_to(from + WINDOW, from)
      end

      def self.transition_problem(name, naive, transition)
        before = transition.previous_offset.observed_utc_offset
        after = transition.offset.observed_utc_offset
        return nil if after == before

        at = transition.at.to_i
        low, high = [at + before, at + after].minmax
        return nil if high - low > MAX_SPAN

        build(name, naive.then { |cron| first_match(cron, low, high) }, after > before)
      end

      def self.build(name, stamp, skip)
        return nil unless stamp

        Problem.new(kind: skip ? "dst-skip" : "dst-repeat", message: Time.at(stamp).utc.strftime("%Y-%m-%d"),
                    tasks: [name])
      end

      def self.first_match(naive, low, high)
        first = (low / 60.0).ceil * 60
        (first...high).step(60).find { |second| naive.match?(Time.at(second).utc) }
      end

      private_class_method :skips_hours?, :transitions, :transition_problem, :first_match, :build
    end
  end
end

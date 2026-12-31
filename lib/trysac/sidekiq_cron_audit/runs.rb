# frozen_string_literal: true

module Trysac
  module SidekiqCronAudit
    # Crowded minutes and drift computations.
    module Runs
      # Finds the minutes of the next day with too many tasks.
      #
      # @param parsed [Array] pairs of entry and parsed cron
      # @param now [Time] start of the window
      # @param limit [Integer] tasks allowed in the same minute
      # @return [Array<Problem>] one problem per crowded minute
      def self.crowded(parsed, now, limit)
        start = Time.at(now.to_i).utc
        buckets = buckets(parsed, start)
        buckets.sort_by(&:first).filter_map { |minute, names| crowded_problem(minute, names, limit) }
      end

      def self.buckets(parsed, start)
        buckets = Hash.new { |hash, key| hash[key] = [] }
        parsed.each { |entry, cron| minutes(cron, start).each { |minute| buckets[minute] << entry.name } }
        buckets
      end

      def self.minutes(cron, start)
        runs = Schedule.occurrences(cron, start, start.to_i + CronAudit::CROWDED_WINDOW,
                                    CronAudit::MAX_CROWDED_RUNS)
        runs.map { |second| second / 60 }.uniq
      end

      def self.crowded_problem(minute, names, limit)
        return nil unless names.size > limit

        label = Time.at(minute * 60).utc.strftime("%H:%M")
        shown = names.map { |name| name[0, CronAudit::MAX_FIELD] }.join(", ")
        Problem.new(kind: "crowded", message: "#{label} #{shown}", tasks: names)
      end

      # Compares the real runs of one entry with its due times.
      #
      # @param entry [Entry] the schedule entry
      # @param runs [Hash{String => Array<Time>}] real run times per task name
      # @param since [Time] start of the examined period, excluded
      # @param now [Time] end of the examined period, included
      # @param limit [Integer] allowed delay in seconds
      # @return [Array<Problem>] drift and missed problems
      def self.entry_drift(entry, runs, since, now, limit)
        cron = entry.mapping? ? Schedule.parse(entry.cron) : nil
        return [] unless cron

        observed = observed_runs(runs[entry.name] || runs[entry.name.to_sym])
        problems(entry.name, due_runs(entry.name, cron, since, now), observed, limit)
      end

      def self.problems(name, dues, observed, limit)
        dues.each_with_index.filter_map do |due, index|
          drift_problem(name, due, dues[index + 1], observed, limit)
        end
      end

      def self.due_runs(name, cron, since, now)
        max = CronAudit::MAX_DUE_RUNS
        dues = Schedule.occurrences(cron, Time.at(since.to_i).utc, now.to_i, max + 1)
        raise LimitError, "more than #{max} due runs for #{name[0, CronAudit::MAX_FIELD]}" if dues.size > max

        dues
      end

      def self.observed_runs(list)
        list = [] if list.nil?
        list = [list] if list.is_a?(Time)
        raise InputError, "runs must hold Time values" unless list.is_a?(Array) && list.all?(Time)

        list.map(&:to_i).sort
      end

      def self.drift_problem(name, due, upper, observed, limit)
        run = observed.find { |second| second >= due && (upper.nil? || second < upper) }
        return Problem.new(kind: "missed", message: Time.at(due).utc.strftime("%H:%M:%S"), tasks: [name]) if run.nil?

        delay = run - due
        delay > limit ? Problem.new(kind: "drift", message: "#{delay} s", tasks: [name]) : nil
      end

      private_class_method :buckets, :problems, :minutes, :crowded_problem, :due_runs, :observed_runs, :drift_problem
    end
  end
end

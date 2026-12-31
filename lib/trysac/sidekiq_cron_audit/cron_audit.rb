# frozen_string_literal: true

# Tools published by Trysac.
module Trysac
  module SidekiqCronAudit
    # The audits. Times are always given by the caller; the system clock is never read.
    module CronAudit
      # Default number of tasks allowed in the same minute.
      DEFAULT_CROWDED_LIMIT = 10
      # Default allowed delay, in seconds, of a real run.
      DEFAULT_DRIFT_LIMIT = 300
      # Length of the window, in seconds, searched for crowded minutes.
      CROWDED_WINDOW = 86_400
      # Most runs of one task examined for crowded minutes.
      MAX_CROWDED_RUNS = 1_500
      # Most due runs of one task examined by drift.
      MAX_DUE_RUNS = 10_000
      # Longest task name or class kept in a message.
      MAX_FIELD = 100

      # Audits a schedule given as YAML text.
      #
      # @param source [String] the YAML text
      # @param now [Time] the reference time for time zone and crowding checks
      # @param known_classes [Array<String, Class>, nil] known job classes; nil skips the check
      # @param crowded_limit [Integer] most tasks allowed in the same minute
      # @return [Report] the problems found
      # @raise [Error] on invalid input, invalid YAML or an exceeded limit
      def self.check(source, now:, known_classes: nil, crowded_limit: DEFAULT_CROWDED_LIMIT)
        validate_time!(now, "now")
        validate_limit!(crowded_limit, "crowded_limit")
        entries, problems = ScheduleFile.load(source)
        known = normalize_known(known_classes)
        parsed = []
        entries.each { |entry| problems.concat(inspect_entry(entry, known, parsed)) }
        problems.concat(duplicates(parsed), dst_problems(parsed, now), Runs.crowded(parsed, now, crowded_limit))
        Report.new(problems)
      end

      # Audits a schedule file.
      #
      # Takes the same keyword options as {check}.
      #
      # @param path [String, Pathname] the file
      # @return [Report] the problems found
      # @raise [Error] when the file cannot be read or is too large, or on the errors of {check}
      def self.check_file(path, **)
        check(read_file(path), **)
      end

      # Compares a log of real runs with the due times of the schedule.
      #
      # @param source [String] the YAML text
      # @param runs [Hash{String => Array<Time>}] real run times per task name
      # @param since [Time] start of the examined period, excluded
      # @param now [Time] end of the examined period, included
      # @param limit [Integer] allowed delay in seconds
      # @return [Report] drift and missed problems
      # @raise [Error] on invalid input
      def self.drift(source, runs:, since:, now:, limit: DEFAULT_DRIFT_LIMIT)
        validate_time!(now, "now")
        validate_time!(since, "since")
        validate_limit!(limit, "limit")
        raise InputError, "since must be before now" unless since < now
        raise InputError, "runs must be a Hash of task name to Times" unless runs.is_a?(Hash)

        entries = ScheduleFile.load(source).first
        Report.new(entries.flat_map { |entry| Runs.entry_drift(entry, runs, since, now, limit) })
      end

      def self.read_file(path)
        file = File.path(path)
        if File.size(file) > ScheduleFile::MAX_BYTES
          raise LimitError, "file larger than #{ScheduleFile::MAX_BYTES} bytes"
        end

        File.read(file, encoding: "UTF-8")
      rescue SystemCallError, TypeError
        raise InputError, "cannot read the schedule file"
      end

      def self.validate_time!(value, label)
        raise InputError, "#{label} must be a Time" unless value.is_a?(Time)
      end

      def self.validate_limit!(value, label)
        raise InputError, "#{label} must be a non-negative Integer" unless value.is_a?(Integer) && value >= 0
      end

      def self.normalize_known(known)
        return nil if known.nil?
        raise InputError, "known_classes must be enumerable" unless known.respond_to?(:map)

        known.map(&:to_s)
      end

      def self.clip(text)
        text.to_s[0, MAX_FIELD]
      end

      def self.entry_problem(kind, entry, detail)
        Problem.new(kind: kind, message: "#{clip(entry.name)}: #{detail}", tasks: [entry.name])
      end

      def self.inspect_entry(entry, known, parsed)
        return [entry_problem("invalid-entry", entry, "not a mapping")] unless entry.mapping?

        found = class_problems(entry, known)
        cron = Schedule.parse(entry.cron)
        if cron
          parsed << [entry, cron]
        else
          found << entry_problem("invalid-cron", entry, clip(entry.cron.nil? ? "(missing)" : entry.cron))
        end
        found
      end

      def self.class_problems(entry, known)
        klass = entry.klass
        return [entry_problem("invalid-entry", entry, "class missing")] unless klass.is_a?(String) && !klass.empty?
        return [] if known.nil? || known.include?(klass)

        [entry_problem("missing-class", entry, clip(klass))]
      end

      def self.duplicates(parsed)
        parsed.group_by { |entry, _cron| [entry.klass, entry.args] }.values.flat_map do |group|
          next [] if group.size < 2

          by_signature = group.group_by { |_entry, cron| Schedule.signature(cron) }
          by_signature.values.filter_map { |same| duplicate_problem(same) }
        end
      end

      def self.duplicate_problem(same)
        return nil if same.size < 2

        names = same.map { |entry, _cron| entry.name }
        Problem.new(kind: "duplicate", message: names.map { |name| clip(name) }.join(", "), tasks: names)
      end

      def self.dst_problems(parsed, now)
        parsed.flat_map { |entry, _cron| Dst.problems(entry.name, entry.cron, now) }
      end

      private_class_method :read_file, :validate_time!, :validate_limit!, :normalize_known, :clip, :entry_problem,
                           :inspect_entry, :class_problems, :duplicates, :duplicate_problem, :dst_problems
    end
  end
end

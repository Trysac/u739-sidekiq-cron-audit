# frozen_string_literal: true

require "rake"
require "trysac/sidekiq_cron_audit"

module Trysac
  module SidekiqCronAudit
    # Rake integration: `require "trysac/sidekiq_cron_audit/rake_task"` then call {RakeTask.define}.
    module RakeTask
      # Schedule file used when the task gets no argument.
      DEFAULT_PATH = "config/schedule.yml"
      # Name of the Rake task.
      TASK_NAME = "cron:audit"
      # Environment variable with a comma-separated list of known job classes.
      KNOWN_CLASSES_ENV = "CRON_AUDIT_KNOWN_CLASSES"
      # The only place a wall clock is read: the command line edge, never the library.
      SYSTEM_CLOCK = -> { Time.at(Process.clock_gettime(Process::CLOCK_REALTIME)).utc }

      # Audits a file and prints the result.
      #
      # @param path [String] the schedule file
      # @param out [IO] where problems are printed
      # @param err [IO] where errors are printed
      # @param now [Time] the reference time
      # @param known_classes [Array<String>, nil] known job classes
      # @return [Integer] 0 without problems, 1 with problems, 2 when the file cannot be audited
      def self.run(path, now:, out: $stdout, err: $stderr, known_classes: nil)
        report = CronAudit.check_file(path, now: now, known_classes: known_classes)
        report.each { |problem| out.puts(problem.to_s) }
        out.puts(report.ok? ? "no problems found" : "#{report.count} problem(s) found")
        report.ok? ? 0 : 1
      rescue Error => e
        err.puts("error #{e.code}: #{e.message}")
        2
      end

      # @param env [Hash, ENV] the environment
      # @return [Array<String>, nil] the known classes from the environment, nil when unset
      def self.known_classes(env)
        value = env[KNOWN_CLASSES_ENV]
        return nil if value.nil? || value.strip.empty?

        value.split(",").map(&:strip).reject(&:empty?)
      end

      # Defines the `cron:audit[path]` task; it exits with code 1 when there are problems.
      #
      # @return [void]
      def self.define
        return if Rake::Task.task_defined?(TASK_NAME)

        task = Rake::Task.define_task(TASK_NAME, :path) do |_task, args|
          code = run(args[:path] || DEFAULT_PATH, now: SYSTEM_CLOCK.call, known_classes: known_classes(ENV))
          exit(code) unless code.zero?
        end
        task.add_description("Audit a Sidekiq cron schedule file: cron:audit[config/schedule.yml]")
      end
    end
  end
end

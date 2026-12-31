# frozen_string_literal: true

require "yaml"

module Trysac
  module SidekiqCronAudit
    # Reads a schedule file: safe YAML loading plus detection of repeated keys, which YAML hides.
    module ScheduleFile
      # Largest schedule accepted, in bytes.
      MAX_BYTES = 1_000_000
      # Most tasks accepted in one schedule.
      MAX_TASKS = 10_000
      # Deepest YAML nesting accepted.
      MAX_DEPTH = 32

      # One task of the schedule: its name and its raw configuration.
      Entry = Data.define(:name, :config) do
        # @return [Boolean] true when the configuration is a mapping
        def mapping?
          config.is_a?(Hash)
        end

        # @return [Object, nil] the `class` value
        def klass
          mapping? ? config["class"] : nil
        end

        # @return [Object, nil] the `cron` value
        def cron
          mapping? ? config["cron"] : nil
        end

        # @return [Object] the `args` value, an empty array when absent
        def args
          mapping? && !config["args"].nil? ? config["args"] : []
        end
      end

      # Loads a schedule.
      #
      # @param source [String] YAML text
      # @return [Array(Array<Entry>, Array<Problem>)] the entries and the duplicate-key problems
      # @raise [InputError, LimitError, ParseError] on bad input
      def self.load(source)
        validate!(source)
        problems = duplicate_keys(source)
        [entries(read_yaml(source)), problems]
      end

      def self.validate!(source)
        raise InputError, "schedule must be a String" unless source.is_a?(String)
        raise LimitError, "schedule larger than #{MAX_BYTES} bytes" if source.bytesize > MAX_BYTES
        raise ParseError, "schedule is not valid UTF-8" unless source.valid_encoding?
      end

      def self.read_yaml(source)
        YAML.safe_load(source, permitted_classes: [], aliases: false)
      rescue Psych::Exception => e
        raise ParseError, "invalid YAML (#{e.class.name})"
      end

      def self.entries(data)
        return [] if data.nil?
        raise ParseError, "schedule must be a mapping of task names" unless data.is_a?(Hash)
        raise LimitError, "more than #{MAX_TASKS} tasks" if data.size > MAX_TASKS

        data.map { |name, config| Entry.new(name: name.to_s, config: config) }
      end

      def self.duplicate_keys(source)
        document = Psych.parse(source)
        problems = []
        walk(document.root, 0, [], problems) if document
        problems
      rescue Psych::Exception => e
        raise ParseError, "invalid YAML (#{e.class.name})"
      end

      def self.walk(node, depth, path, problems)
        raise LimitError, "YAML nested deeper than #{MAX_DEPTH}" if depth > MAX_DEPTH

        case node
        when Psych::Nodes::Mapping then walk_mapping(node, depth, path, problems)
        when Psych::Nodes::Sequence then node.children.each { |child| walk(child, depth + 1, path, problems) }
        end
      end

      def self.walk_mapping(node, depth, path, problems)
        seen = {}
        node.children.each_slice(2) do |key, value|
          label = note_key(seen, key)
          walk(value, depth + 1, label ? path + [label] : path, problems)
        end
        seen.each { |label, lines| problems << repeated_key(path + [label], lines) if lines.size > 1 }
      end

      def self.note_key(seen, key)
        return nil unless key.is_a?(Psych::Nodes::Scalar)

        (seen[key.value] ||= []) << (key.start_line + 1)
        key.value
      end

      def self.repeated_key(path, lines)
        Problem.new(kind: "duplicate-key", message: "#{path.join(".")[0, 100]}: lines #{lines.join(" and ")}",
                    lines: lines)
      end

      private_class_method :validate!, :read_yaml, :entries, :duplicate_keys, :walk, :walk_mapping, :repeated_key,
                           :note_key
    end
  end
end

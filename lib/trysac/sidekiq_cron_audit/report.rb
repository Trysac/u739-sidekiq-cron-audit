# frozen_string_literal: true

module Trysac
  module SidekiqCronAudit
    # An immutable list of problems.
    class Report
      include Enumerable

      # @return [Array<Problem>] the problems, in the order they were found
      attr_reader :problems

      # @param problems [Array<Problem>] the problems
      def initialize(problems)
        @problems = problems.dup.freeze
        freeze
      end

      # Yields every problem.
      #
      # @return [Enumerator, Report]
      def each(&block)
        return enum_for(:each) { problems.size } unless block

        problems.each(&block)
        self
      end

      # @return [Boolean] true when there are no problems
      def ok?
        problems.empty?
      end

      # @return [Array<String>] the distinct kinds found
      def kinds
        problems.map(&:kind).uniq
      end

      # @param kind [String, Symbol] a problem kind
      # @return [Array<Problem>] the problems of that kind
      def of_kind(kind)
        problems.select { |problem| problem.kind == kind.to_s }
      end

      # @param other [Report] another report
      # @return [Report] a report with the problems of both
      def +(other)
        Report.new(problems + other.problems)
      end

      # @return [String] one line per problem
      def to_s
        problems.join("\n")
      end
    end
  end
end

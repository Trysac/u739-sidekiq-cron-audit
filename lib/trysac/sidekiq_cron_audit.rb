# frozen_string_literal: true

require_relative "sidekiq_cron_audit/version"
require_relative "sidekiq_cron_audit/blank_input_error"
require_relative "sidekiq_cron_audit/text"

# The namespace of the Trysac factory's Ruby libraries.
module Trysac
  # Checks Sidekiq cron schedules for duplicates, overlaps, missing classes, time zone traps and runs
  # that did not happen on time
  module SidekiqCronAudit
  end
end

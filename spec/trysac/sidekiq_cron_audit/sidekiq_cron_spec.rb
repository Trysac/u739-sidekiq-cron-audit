# frozen_string_literal: true

require "sidekiq-cron"
require "yaml"

RSpec.describe "Sidekiq::Cron::Job compatibility" do
  let(:fixture) { File.expand_path("../../fixtures/good.yml", __dir__) }

  it "accepts the cron expressions of the fixture, with no Redis" do
    # A job given without its status or last run asks Redis for them, so both are given here.
    YAML.safe_load_file(fixture).each do |name, config|
      job = Sidekiq::Cron::Job.new("name" => name, "class" => config["class"], "cron" => config["cron"],
                                   "args" => config["args"], "status" => "enabled",
                                   "last_enqueue_time" => "2026-01-31 00:00:00 +0000")
      expect(job.valid?).to be(true), job.errors.inspect
    end
  end

  it "agrees with the audit on the same fixture" do
    report = Trysac::SidekiqCronAudit::CronAudit.check_file(fixture, now: Time.utc(2026, 1, 31))
    expect(report).to be_ok
  end
end

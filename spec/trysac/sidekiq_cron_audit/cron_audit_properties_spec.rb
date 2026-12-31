# frozen_string_literal: true

RSpec.describe "CronAudit properties" do
  let(:audit) { Trysac::SidekiqCronAudit::CronAudit }
  let(:now) { Time.utc(2026, 1, 31) }

  def task(name, cron)
    ["#{name}:", "  class: SyncJob", "  cron: '#{cron}'", "  args: [1]", ""].join("\n")
  end

  it "agrees with a minute-set oracle on duplicate detection" do
    steps = [1, 2, 3, 4, 5, 6, 10, 12, 15, 20, 30, 60]
    random = Random.new(42)
    40.times do
      first = steps.sample(random: random)
      second = steps.sample(random: random)
      yaml = task("a", "*/#{first} * * * *") + task("b", "*/#{second} * * * *")
      same = (0...60).step(first).to_a == (0...60).step(second).to_a
      expect(audit.check(yaml, now: now).of_kind("duplicate").size).to eq(same ? 1 : 0)
    end
  end

  it "reports drift exactly when the delay is over the limit" do
    random = Random.new(7)
    yaml = task("hourly", "0 * * * *")
    20.times do
      delay = random.rand(0..900)
      runs = { "hourly" => [Time.utc(2026, 1, 31, 10) + delay] }
      report = audit.drift(yaml, runs: runs, since: Time.utc(2026, 1, 31, 9, 30), now: Time.utc(2026, 1, 31, 10, 30))
      expect(report.of_kind("drift").size).to eq(delay > 300 ? 1 : 0)
    end
  end

  it "raises only typed errors on random text" do
    random = Random.new(1)
    alphabet = ["a", ":", " ", "\n", "*", "[", "]", "-", "&", "1", "'"]
    100.times do
      text = Array.new(random.rand(0..40)) { alphabet.sample(random: random) }.join
      begin
        audit.check(text, now: now)
      rescue Trysac::SidekiqCronAudit::Error => e
        expect(e.message.length).to be <= 200
      end
    end
  end
end

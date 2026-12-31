# frozen_string_literal: true

require "trysac/sidekiq_cron_audit"

RSpec.describe Trysac::SidekiqCronAudit::CronAudit do
  let(:now) { Time.utc(2026, 1, 31) }
  let(:fixtures) { File.expand_path("../../fixtures", __dir__) }
  let(:errors) { Trysac::SidekiqCronAudit }

  def task(name, klass, cron, args: "[1]")
    ["#{name}:", "  class: #{klass}", "  cron: '#{cron}'", "  args: #{args}", ""].join("\n")
  end

  def audit(yaml, **)
    described_class.check(yaml, now: now, **).map(&:to_s)
  end

  describe ".check" do
    it "reports two entries with the class SyncJob, the same arguments and */5 * * * *" do
      yaml = task("sync_a", "SyncJob", "*/5 * * * *") + task("sync_b", "SyncJob", "*/5 * * * *")
      expect(audit(yaml)).to eq(["duplicate sync_a, sync_b"])
    end

    it "does not report different arguments or classes" do
      yaml = task("a", "SyncJob", "*/5 * * * *") + task("b", "SyncJob", "*/5 * * * *", args: "[2]") +
             task("c", "OtherJob", "*/5 * * * *")
      expect(audit(yaml)).to eq([])
    end

    it "detects 0 * * * * and */60 * * * * as the same schedule" do
      yaml = task("a", "SyncJob", "0 * * * *") + task("b", "SyncJob", "*/60 * * * *")
      expect(audit(yaml)).to eq(["duplicate a, b"])
    end

    it "does not merge different schedules" do
      yaml = task("a", "SyncJob", "0 * * * *") + task("b", "SyncJob", "5 * * * *")
      expect(audit(yaml)).to eq([])
    end

    it "reports a class that is not in the list of known classes" do
      yaml = task("old_job", "OldJob", "0 0 * * *") + task("sync_a", "SyncJob", "5 0 * * *")
      expect(audit(yaml, known_classes: ["SyncJob"])).to eq(["missing-class old_job: OldJob"])
    end

    it "skips the class check without a list" do
      expect(audit(task("old_job", "OldJob", "0 0 * * *"))).to eq([])
    end

    it "reports an invalid expression and still checks the other entries" do
      yaml = task("nightly", "NightlyJob", "61 * * * *") + task("old_job", "OldJob", "0 0 * * *")
      expect(audit(yaml, known_classes: ["NightlyJob"])).to eq(
        ["invalid-cron nightly: 61 * * * *", "missing-class old_job: OldJob"]
      )
    end

    it "reports a missing or non-string cron, a missing class and a non-mapping entry" do
      yaml = "a:\n  class: AJob\nb:\n  cron: '0 0 * * *'\nc: 5\nd:\n  class: DJob\n  cron: 12\n"
      expect(audit(yaml)).to eq(
        ["invalid-cron a: (missing)", "invalid-entry b: class missing", "invalid-entry c: not a mapping",
         "invalid-cron d: 12"]
      )
    end

    it "accepts an empty document" do
      expect(audit("")).to eq([])
    end
  end

  describe "daylight saving time" do
    it "reports a skipped run in New York" do
      expect(audit(task("n", "NightJob", "30 2 * * * America/New_York"))).to eq(["dst-skip 2026-03-08"])
    end

    it "reports a repeated run in New York" do
      expect(audit(task("n", "NightJob", "30 1 * * * America/New_York"))).to eq(["dst-repeat 2026-11-01"])
    end

    it "reports nothing in UTC or without a zone" do
      yaml = task("a", "AJob", "30 2 * * * UTC") + task("b", "BJob", "30 1 * * * UTC") +
             task("c", "CJob", "30 2 * * *")
      expect(audit(yaml)).to eq([])
    end

    it "computes the window from the now given by the caller" do
      yaml = task("n", "NightJob", "30 2 * * * America/New_York")
      later = described_class.check(yaml, now: Time.utc(2026, 3, 9)).map(&:to_s)
      expect(later).to eq([])
    end
  end

  describe "independence from the time zone of the machine" do
    around do |example|
      previous = ENV.fetch("TZ", nil)
      ENV["TZ"] = "Asia/Tokyo"
      example.run
    ensure
      ENV["TZ"] = previous
    end

    it "finds the same skipped run" do
      expect(audit(task("n", "NightJob", "30 2 * * * America/New_York"))).to eq(["dst-skip 2026-03-08"])
    end

    it "reads a schedule without a zone, also a named one, in UTC" do
      yaml = task("a", "AJob", "0 0 * * *") + task("b", "BJob", "@daily")
      expect(audit(yaml, crowded_limit: 1)).to eq(["crowded 00:00 a, b"])
    end
  end

  describe "crowded minutes" do
    def crowded_yaml(count)
      (0...count).map { |i| task(format("job_%02d", i), "Job#{i}", "0 0 * * *") }.join
    end

    it "reports more than 10 tasks at the same minute with the names" do
      names = (0..10).map { |i| format("job_%02d", i) }
      expect(audit(crowded_yaml(11))).to eq(["crowded 00:00 #{names.join(", ")}"])
    end

    it "accepts exactly 10 tasks" do
      expect(audit(crowded_yaml(10))).to eq([])
    end

    it "lets the limit be raised" do
      expect(audit(crowded_yaml(11), crowded_limit: 20)).to eq([])
    end

    it "lets the limit be lowered" do
      expect(audit(crowded_yaml(4), crowded_limit: 3)).to eq(["crowded 00:00 job_00, job_01, job_02, job_03"])
    end
  end

  describe "repeated keys" do
    it "reports the lines 3 and 9 of the fixture" do
      report = described_class.check(File.read(File.join(fixtures, "duplicate_key.yml")), now: now)
      problem = report.of_kind("duplicate-key").first
      expect(problem.lines).to eq([3, 9])
      expect(problem.to_s).to eq("duplicate-key sync_a: lines 3 and 9")
    end

    it "finds repeated keys inside a task" do
      report = described_class.check("a:\n  class: AJob\n  cron: '0 0 * * *'\n  cron: '1 0 * * *'\n", now: now)
      expect(report.map(&:to_s)).to eq(["duplicate-key a.cron: lines 3 and 4"])
    end
  end

  describe "invalid input" do
    it "rejects a non-String source" do
      expect { described_class.check(nil, now: now) }.to raise_error(errors::InputError) { |e|
        expect(e.code).to eq("invalid_input")
      }
    end

    it "rejects a source over the size limit" do
      expect { audit("a" * 1_000_001) }.to raise_error(errors::LimitError) { |e|
        expect(e.code).to eq("limit_exceeded")
      }
    end

    it "rejects invalid UTF-8" do
      expect { audit("a: \xFF".dup.force_encoding("UTF-8")) }.to raise_error(errors::ParseError)
    end

    it "rejects broken YAML with a code" do
      expect { audit("a: [") }.to raise_error(errors::ParseError) { |e| expect(e.code).to eq("parse_error") }
    end

    it "rejects aliases and Ruby objects" do
      expect { audit("a: &x 1\nb: *x") }.to raise_error(errors::ParseError)
      expect { audit("a: !ruby/object:Object {}") }.to raise_error(errors::ParseError)
    end

    it "rejects a schedule that is not a mapping" do
      expect { audit("- 1\n- 2\n") }.to raise_error(errors::ParseError)
    end

    it "rejects too deep nesting and too many tasks" do
      expect { audit("a: #{"[" * 40}#{"]" * 40}") }.to raise_error(errors::LimitError)
      many = (0..10_000).map { |i| "k#{i}: 1" }.join("\n")
      expect { audit(many) }.to raise_error(errors::LimitError)
    end

    it "rejects bad options" do
      expect { described_class.check("", now: "2026-01-31") }.to raise_error(errors::InputError)
      expect { audit("", crowded_limit: -1) }.to raise_error(errors::InputError)
      expect { audit("", known_classes: 5) }.to raise_error(errors::InputError)
    end

    it "never puts more than 200 characters in an error message" do
      expect(errors::Error.new("x" * 500).message.length).to eq(200)
      expect(errors::Error.new.code).to eq("error")
    end
  end

  describe ".check_file" do
    it "audits a file" do
      report = described_class.check_file(File.join(fixtures, "good.yml"), now: now,
                                                                           known_classes: %w[SyncJob ReportJob])
      expect(report).to be_ok
    end

    it "rejects a missing file, a directory and a non-path" do
      expect do
        described_class.check_file(File.join(fixtures, "nope.yml"), now: now)
      end.to raise_error(errors::InputError)
      expect { described_class.check_file(fixtures, now: now) }.to raise_error(errors::InputError)
      expect { described_class.check_file(5, now: now) }.to raise_error(errors::InputError)
    end

    it "rejects a file over the size limit" do
      allow(File).to receive(:size).and_return(2_000_000)
      expect do
        described_class.check_file(File.join(fixtures, "good.yml"), now: now)
      end.to raise_error(errors::LimitError)
    end
  end

  describe ".drift" do
    let(:since) { Time.utc(2026, 1, 31, 9, 30) }
    let(:later) { Time.utc(2026, 1, 31, 11, 30) }

    def hourly
      task("hourly", "HourlyJob", "0 * * * *")
    end

    def drift(runs, **)
      described_class.drift(hourly, runs: runs, since: since, now: later, **).map(&:to_s)
    end

    it "reports drift 420 s with a limit of 300 and missed 11:00:00" do
      runs = { "hourly" => [Time.utc(2026, 1, 31, 10, 7, 0)] }
      expect(drift(runs, limit: 300)).to eq(["drift 420 s", "missed 11:00:00"])
    end

    it "reports a task due at 10:00:00 that ran at 10:07:00" do
      runs = { "hourly" => [Time.utc(2026, 1, 31, 10, 7, 0)] }
      expect(drift(runs, limit: 300).first).to eq("drift 420 s")
    end

    it "accepts runs within the limit" do
      runs = { hourly: [Time.utc(2026, 1, 31, 10, 0, 0), Time.utc(2026, 1, 31, 11, 0, 30)] }
      expect(drift(runs)).to eq([])
      expect(drift({ "hourly" => Time.utc(2026, 1, 31, 10, 7, 0) }, limit: 500)).to eq(["missed 11:00:00"])
    end

    it "reports every due run of a task with no log" do
      expect(drift({})).to eq(["missed 10:00:00", "missed 11:00:00"])
    end

    it "skips invalid entries" do
      yaml = "a: 1\nb:\n  class: BJob\n  cron: '61 * * * *'\n"
      expect(described_class.drift(yaml, runs: {}, since: since, now: later).to_a).to eq([])
    end

    it "rejects bad input" do
      expect { drift([]) }.to raise_error(errors::InputError)
      expect { drift({ "hourly" => ["10:00"] }) }.to raise_error(errors::InputError)
      expect { drift({ "hourly" => 5 }) }.to raise_error(errors::InputError)
    end

    it "rejects a reversed period and a bad limit" do
      expect { described_class.drift(hourly, runs: {}, since: later, now: since) }.to raise_error(errors::InputError)
      expect { drift({}, limit: "x") }.to raise_error(errors::InputError)
    end

    it "limits the number of due runs" do
      yaml = task("minutely", "MinuteJob", "* * * * *")
      expect do
        described_class.drift(yaml, runs: {}, since: Time.utc(2026, 1, 1), now: Time.utc(2026, 3, 1))
      end.to raise_error(errors::LimitError)
    end
  end

  describe "Problem and Report" do
    let(:problem) { Trysac::SidekiqCronAudit::Problem.new(kind: "crowded", message: "00:00 a, b", tasks: %w[a b]) }
    let(:report) { Trysac::SidekiqCronAudit::Report.new([problem]) }

    it "formats and freezes a problem" do
      expect(problem.to_s).to eq("crowded 00:00 a, b")
      expect(problem.tasks).to be_frozen
      expect(problem.lines).to eq([])
    end

    it "enumerates" do
      expect(report.each.size).to eq(1)
      expect(report.each { nil }).to equal(report)
    end

    it "filters by kind" do
      expect(report.kinds).to eq(["crowded"])
      expect(report.of_kind(:crowded)).to eq([problem])
    end

    it "merges and prints" do
      expect((report + report).count).to eq(2)
      expect(report.to_s).to eq("crowded 00:00 a, b")
    end

    it "knows when it is ok" do
      expect(report).not_to be_ok
      expect(Trysac::SidekiqCronAudit::Report.new([])).to be_ok
    end
  end

  describe "Dst" do
    let(:dst) { Trysac::SidekiqCronAudit::Dst }

    it "returns problems for a zone" do
      expect(dst.problems("n", "30 2 * * * America/New_York", now).map(&:to_s)).to eq(["dst-skip 2026-03-08"])
    end

    it "returns none for a bad zone or no zone" do
      expect(dst.problems("n", "30 2 * * * Nowhere/Land", now)).to eq([])
      expect(dst.problems("n", "30 2 * * *", now)).to eq([])
    end

    it "returns none for a task that runs in every hour" do
      ["*/5 * * * *", "0 * * * *", "0 */1 * * *", "15 0-23 * * *"].each do |cron|
        expect(dst.problems("n", "#{cron} America/New_York", now)).to eq([]), cron
      end
    end

    it "still reports a task that skips some hours" do
      kinds = dst.problems("n", "30 1-3 * * * America/New_York", now).map(&:kind)
      expect(kinds).to eq(%w[dst-skip dst-repeat])
    end

    it "returns none for a zone that never changes the clock" do
      %w[UTC Etc/GMT+5 Asia/Tokyo].each do |zone|
        expect(dst.problems("n", "30 2 * * * #{zone}", now)).to eq([]), zone
      end
    end
  end
end

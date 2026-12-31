# frozen_string_literal: true

require "open3"
require "rbconfig"
require "stringio"
require "tmpdir"
require "trysac/sidekiq_cron_audit/rake_task"

RSpec.describe Trysac::SidekiqCronAudit::RakeTask do
  let(:fixtures) { File.expand_path("../../fixtures", __dir__) }
  let(:lib) { File.expand_path("../../../lib", __dir__) }
  let(:now) { Time.utc(2026, 1, 31) }

  it "returns 1 and prints the problems" do
    out = StringIO.new
    code = described_class.run(File.join(fixtures, "problems.yml"), now: now, out: out)
    expect(code).to eq(1)
    expect(out.string).to include("duplicate sync_a, sync_b", "invalid-cron nightly: 61 * * * *", "2 problem(s) found")
  end

  it "returns 0 without problems" do
    out = StringIO.new
    expect(described_class.run(File.join(fixtures, "good.yml"), now: now, out: out)).to eq(0)
    expect(out.string).to eq("no problems found\n")
  end

  it "returns 2 and writes the error when the file cannot be audited" do
    err = StringIO.new
    code = described_class.run(File.join(fixtures, "nope.yml"), now: now, out: StringIO.new, err: err)
    expect(code).to eq(2)
    expect(err.string).to start_with("error invalid_input:")
  end

  it "reads the known classes from the environment" do
    expect(described_class.known_classes({})).to be_nil
    expect(described_class.known_classes({ "CRON_AUDIT_KNOWN_CLASSES" => " " })).to be_nil
    expect(described_class.known_classes({ "CRON_AUDIT_KNOWN_CLASSES" => "A, B," })).to eq(%w[A B])
  end

  it "defines the task once and exits with code 1 on problems" do
    original = Rake.application
    Rake.application = Rake::Application.new
    described_class.define
    described_class.define
    expect { Rake::Task["cron:audit"].invoke(File.join(fixtures, "problems.yml")) }
      .to raise_error(SystemExit) { |e| expect(e.status).to eq(1) }
    Rake::Task["cron:audit"].reenable
    expect { Rake::Task["cron:audit"].invoke(File.join(fixtures, "good.yml")) }.to output(/no problems/).to_stdout
  ensure
    Rake.application = original
  end

  def run_rake(dir, target)
    rakefile = File.join(dir, "Rakefile")
    File.write(rakefile, "require 'trysac/sidekiq_cron_audit/rake_task'\nTrysac::SidekiqCronAudit::RakeTask.define\n")
    command = [RbConfig.ruby, "-I", lib, "-e", "require 'rake'; Rake.application.run", "--", "-f", rakefile]
    Open3.capture3(*command, target)
  end

  it "ends with code 1 when started as a separate process" do
    Dir.mktmpdir do |dir|
      out, _err, bad = run_rake(dir, "cron:audit[#{File.join(fixtures, "problems.yml")}]")
      expect(bad.exitstatus).to eq(1)
      expect(out).to include("duplicate sync_a, sync_b")
    end
  end

  it "ends with code 0 without problems as a separate process" do
    Dir.mktmpdir do |dir|
      expect(run_rake(dir, "cron:audit[#{File.join(fixtures, "good.yml")}]").last.exitstatus).to eq(0)
    end
  end

  it "describes the task as cron:audit[config/schedule.yml]" do
    original = Rake.application
    Rake.application = Rake::Application.new
    described_class.define
    expect(Rake::Task["cron:audit"].comment).to include("cron:audit[config/schedule.yml]")
  ensure
    Rake.application = original
  end
end

# sidekiq-cron-audit

Checks Sidekiq cron schedules for duplicates, overlaps, missing classes, time zone traps and runs that did not happen on time.

A schedule file grows until two tasks do the same thing, one points to a class that is gone, and another runs twice on the night the clock changes. This gem reads the schedule file and reports these problems before production does. It does not change schedules, has no web page, and does not connect to Redis.

## Install

The package is not published yet; install it from the repository:

```ruby
gem "u739-sidekiq-cron-audit", git: "https://github.com/Trysac/u739-sidekiq-cron-audit",
                               require: "trysac/sidekiq_cron_audit"
```

Windows has no time zone database of its own: add `gem "tzinfo-data"` there, or every expression with a zone is reported as `invalid-cron`.

## Usage

```ruby
require "trysac/sidekiq_cron_audit"
yaml = <<~YAML
  a: {class: SyncJob, cron: "*/5 * * * *"}
  b: {class: SyncJob, cron: "*/5 * * * *"}
YAML
report = Trysac::SidekiqCronAudit::CronAudit.check(yaml, now: Time.utc(2026, 1, 31))
puts report
```

This prints `duplicate a, b`.

| Finding | Meaning |
|---|---|
| `duplicate a, b` | same class, arguments and schedule (equal next 100 runs from a fixed date) |
| `missing-class name: Klass` | class not in `known_classes:` |
| `invalid-cron name: expr` | expression Fugit (used by Sidekiq::Cron) rejects |
| `dst-skip DATE` / `dst-repeat DATE` | a run falls in a skipped or repeated local hour; tasks that run in every hour are not reported |
| `crowded HH:MM names` | more than `crowded_limit:` (default 10) tasks in one minute |
| `duplicate-key name: lines 3 and 9` | a repeated YAML key |
| `drift 420 s` / `missed 11:00:00` | from `CronAudit.drift` with a log of real runs |

Times always come from the caller (`now:`); the system clock is not used. An expression without a time zone is read in UTC, whatever the zone of the machine; if your Sidekiq process runs in another zone, write the zone in the expression. `CronAudit.check_file(path, now:)` reads a file.

### Limits and errors

A YAML input over 1 MB, more than 10,000 tasks, or nesting deeper than 32 levels is rejected with a typed error. Every error derives from `Trysac::SidekiqCronAudit::Error` and has a stable `code`. Invalid cron expressions do not stop the audit; the other entries are still checked.

### Rake

```ruby
require "trysac/sidekiq_cron_audit/rake_task"
Trysac::SidekiqCronAudit::RakeTask.define
```

`rake cron:audit[config/schedule.yml]` exits with 1 when there are problems and 2 when the file cannot be audited. `CRON_AUDIT_KNOWN_CLASSES` (comma separated) enables the missing-class check.

## How to verify

```
bundle install
bundle exec rspec
ruby scripts/check.rb
```

No spec uses the network or Redis.

## Security

See [docs/SECURITY.md](docs/SECURITY.md) for the threat model and its limits.

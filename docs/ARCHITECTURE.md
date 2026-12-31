# Architecture

`Trysac::SidekiqCronAudit` is a pure Ruby library over Fugit (cron parsing and next runs) and Rake (the optional task). It uses only the standard library plus these gems.

| File | Role |
|---|---|
| `schedule_file.rb` | size, depth and task limits; `YAML.safe_load`; repeated keys found on the Psych AST |
| `schedule.rb` | cron parsing and run computation; schedule signature = first 100 runs after a fixed date |
| `dst.rb` | TZInfo transitions in the next 366 days; naive local-time cron matched against the skipped or repeated interval |
| `cron_audit.rb` | `check`, `check_file`, `drift` |
| `problem.rb`, `report.rb` | immutable result types `Problem` and `Report` |
| `rake_task.rb` | `cron:audit[path]`; the only place a clock is read |

Limits: 1 MB of YAML, 10,000 tasks, nesting depth 32, 10,000 due runs per task for drift, 1,500 runs per task for crowding. Every error derives from `Error` and has a stable `code`.

Crowding is evaluated in UTC over the 24 hours after `now`.

The public API is `CronAudit.check`, `CronAudit.check_file`, `CronAudit.drift`, and the result types `Problem` and `Report`.

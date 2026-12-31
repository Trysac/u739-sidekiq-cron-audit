# Project record

## Objective

Provide a library that checks Sidekiq cron schedules for duplicates, overlaps, missing classes, time zone traps and runs that did not happen on time, so that these problems are found from the schedule file before they reach production.

## Scope

- In scope: reading a schedule file or YAML string; detecting duplicate tasks by comparing their next 100 runs from a fixed date; detecting missing classes against a caller-supplied list; detecting invalid cron expressions; detecting DST skip and repeat; detecting crowded minutes; comparing a log of real runs with the schedule (drift and missed runs); detecting repeated YAML keys; an optional Rake task `cron:audit`.
- Out of scope: changing schedules, a web page, and connecting to Redis. Adding dependencies or I/O beyond these requires an accepted ADR.

## Timeline

| Date | Event                                                 |
| ---- | ----------------------------------------------------- |
| 2026 | Repository created from the factory utility template. |

## Effort metrics

Measured values only; a value that has not been measured stays "pending measurement".

| Metric                  | Value               |
| ----------------------- | ------------------- |
| Tokens (input / output) | 5962713 / 372988    |
| Hours (human)           | pending measurement |
| Cost (USD)              | 1.0871              |

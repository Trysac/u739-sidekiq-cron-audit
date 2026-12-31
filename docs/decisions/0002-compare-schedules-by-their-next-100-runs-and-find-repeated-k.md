# Compare schedules by their next 100 runs and find repeated keys on the YAML AST

Status: accepted (generated, pending human review)

## Context

Cron expressions can be written differently and mean the same schedule (0 * * * * and */60 * * * *), time zones change what a local time means, and YAML silently keeps only the last of a repeated key.

## Decision

Use Fugit, the parser Sidekiq::Cron itself uses, to parse crons. Two entries are the same schedule when their next 100 runs from a fixed date are equal. DST traps come from TZInfo transitions: the cron without its zone is matched against the skipped or repeated wall-clock interval. Repeated keys are read from the Psych AST while the data comes from YAML.safe_load. All times are given by the caller.

## Consequences

Results are deterministic and agree with Sidekiq's own parser. Schedules that differ only after 100 runs are treated as equal. DST detection covers jumps up to 24 hours within 366 days of now. Crowding is limited to 1,500 runs per task in a 24-hour UTC window.

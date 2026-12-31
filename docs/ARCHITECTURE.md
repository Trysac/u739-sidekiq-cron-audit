# Architecture

## Purpose

The gem `u739-sidekiq-cron-audit` is a small, dependency-free Ruby library: Checks Sidekiq cron schedules for duplicates, overlaps, missing classes, time zone traps and runs that did not happen on time

## Shape

```text
caller code --> require "trysac/sidekiq_cron_audit" (lib/trysac/sidekiq_cron_audit.rb)
                    |
                    +-- module Trysac::SidekiqCronAudit (lib/trysac/sidekiq_cron_audit/)
                          +-- modules with pure module functions; no I/O, no global mutable state
                          +-- @api private helpers (optional)
```

- **Public API**: every public module, class, constant and method under `lib/` that is not marked
  `@api private`. Private helpers may change without a major version.
- **Errors**: invalid input raises an `ArgumentError` subclass of the library (such as
  `BlankInputError`) documented with `@raise`. The library never prints, exits, monkey-patches
  core classes or changes global state.
- **Side effects**: none. If a feature needs I/O, accept an IO object, a string or a small duck
  type instead of opening files, and record the choice in an ADR.

## Quality contract

`scripts/check.rb` is the single definition of the gates; `fabrica.json` tells the factory and CI
how to run it. See [TESTING.md](TESTING.md).

## Decisions

Architecture decisions are recorded in [decisions/](decisions/) as numbered ADRs.

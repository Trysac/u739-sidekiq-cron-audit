# Testing

## Running

```sh
bundle exec rspec        # specs, property specs included
ruby scripts/check.rb    # every gate, as CI and the factory run it
```

## Policy

- Line coverage of `lib/` (measured by SimpleCov) must stay at or above 80 %; the gate fails below it, and `# :nocov:` or `# simplecov:disable` comments in `lib/` fail it too.
- Specs exercise the public API. They assert every observable effect: returned values, raised errors (`raise_error`) and their messages.
- Property specs state invariants such as idempotence or round trips over inputs generated with a seeded `Random`, so every run checks the same cases.
- Each bug fix starts with a failing spec that reproduces it.
- Specs are deterministic: no network, no wall clock, no dependence on order (RSpec runs them in random order).

## What the specs cover

- Duplicate detection: two entries with the same class, arguments and schedule are reported; `0 * * * *` and `*/60 * * * *` compare equal on their next 100 runs from a fixed date.
- Missing classes: entries whose class is absent from the supplied list are reported.
- Invalid expressions: `61 * * * *` is reported as `invalid-cron`, and other entries are still checked.
- DST: `30 2 * * * America/New_York` is reported as skipped on 2026-03-08 and `30 1 * * * America/New_York` as repeated on 2026-11-01; the same expressions in UTC produce no finding.
- Crowding: more than the limit of tasks in one minute is reported, and the limit can be changed.
- Drift and missed runs: a due run at 10:00:00 that ran at 10:07:00 gives a 420 s drift; a missing run is reported as missed.
- Clock: runs are computed only from the supplied `now`, tested with 2026-01-31.
- YAML: safe loading is used, and a repeated key is reported with its line numbers.
- Sidekiq::Cron fixture check: a spec loads the fixture with `Sidekiq::Cron::Job` and confirms its expressions are valid, without Redis.
- Rake: a spec runs `cron:audit[...]` as a separate process with `Open3` and checks the exit code.

## Tiers

- Local tier (every gate run, coverage measured here): unit and property specs, plus conformance on small fixtures kept in the repository.
- CI tier: conformance that needs an external tool or a download. Tag the example group or example with `:conformance`; the tests gate excludes the tag (`--tag ~conformance`) unless `scripts/check.rb` runs with `FABRICA_CI=1`, while RuboCop always checks it. The CI `conformance` job sets `FABRICA_CI=1` and runs the full suite. Tools are installed by the optional `ci/conformance-setup.sh` (bash, CI only; verify every download against a pinned SHA-256), and specs call `skip` with a clear message when their tool is missing.

## Layout

Specs live in `spec/`, mirroring `lib/` (`spec/trysac/sidekiq_cron_audit/*_spec.rb`), and start with `require "spec_helper"`. Fixtures and golden files go in `spec/fixtures/` (read them with `File.join(__dir__, "fixtures", ...)` relative to the spec).

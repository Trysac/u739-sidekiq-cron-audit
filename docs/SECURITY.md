# Security notes

## Threat model

The gem `u739-sidekiq-cron-audit` is a pure library without network or Redis access. It reads only the YAML text or file path given by the caller.

Defended:

- **Unsafe YAML**: the schedule is read with `YAML.safe_load`; object instantiation from YAML is not possible.
- **Resource exhaustion from input size and shape**: input over 1 MB, more than 10,000 tasks, or nesting deeper than 32 levels is rejected with a typed error.
- **Object injection**: `Marshal` is not used; no untrusted data is deserialized with it.
- **Hidden duplicate keys**: repeated YAML keys are detected on the Psych AST and reported with line numbers.
- **Clock dependence**: times come from the caller's `now:`; the library does not read the system clock.
- **Supply chain**: standard library plus Fugit and Rake at runtime; every gem pinned by the committed `Gemfile.lock`; bundler-audit and OSV-Scanner over `Gemfile.lock` in the gates; Dependabot weekly updates; actions pinned by commit SHA; MFA required to publish (`rubygems_mfa_required`).
- **Leaked secrets**: `gitleaks` runs in the local gates and in CI; `.env` files and RubyGems credentials are never committed.
- **Insecure code**: RuboCop's Security and Lint cops and the factory's Semgrep rules (`.semgrep/factory-rules.yml`, `nosemgrep` ignored) run in the gates; no command line is built from data.

Not defended:

- **Malicious but within-limit input**: a schedule that stays inside the limits can still cost CPU time, up to the 10,000 task and 1,500 runs per task limits used by crowding and the 10,000 due runs per task limit used by drift.
- **Path trust**: `check_file` and the Rake task open whatever path they are given; restricting paths is the caller's responsibility.
- **Authorization and secrecy of the schedule**: the gem does not authenticate the schedule source or check who wrote it.
- **Accuracy of time zone data on Windows**: without `tzinfo-data`, zoned expressions are reported as `invalid-cron`, which is a false finding rather than a security failure.
- **Live system state**: the gem does not inspect running Sidekiq processes, Redis or deployed jobs; it only audits the file.

## Publishing

Releases are git tags; publishing on RubyGems needs an account with MFA, whose credentials are never stored in the repository.

To report a vulnerability, see [SECURITY.md](../SECURITY.md).

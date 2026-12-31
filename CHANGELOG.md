# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Added CronAudit.check, CronAudit.check_file and CronAudit.drift with Problem and Report, plus a cron:audit Rake task, to audit Sidekiq cron schedules for duplicates, missing classes, invalid crons, DST traps, crowded minutes, repeated YAML keys, drift and missed runs.
- Fixed the DST and crowded-minute checks, which depended on the time zone of the machine: an expression without a zone is now read in UTC.
- Initial project structure from the factory utility template.

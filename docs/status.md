# Implementation status

## Delivered

The initial version contains two independent gemspecs, a Prism-based core, an API and CLI, fixture-based tests, project-aware constant resolution, four profiles, a RuboCop plugin, text/JSON/Markdown/SARIF reports, versioned baselines and regression policies, Git change-list reporting, and GitHub Actions configuration. Each gem can be built and installed independently. The RuboCop plugin uses the core for scoring.

MIT is the initial license. Both candidate names returned HTTP 404 from the RubyGems gem API during preparation. Availability can change. This repository has no configured public remote and the gems are unpublished.

## Verification

- On Ruby 3.4.8, the full suite passed with 14 tests and 58 assertions on both RuboCop 1.75.0 and 1.93.0. Tests cover score parity, inline suppression, multibyte locations, symlink bounds, Git change reporting, baselines, and machine reports.
- Core line coverage was 83.5% (441 of 528 executable lines). RuboCop’s syntax check completed with zero findings across 27 files.
- The Ruby Advisory Database audit reported no known vulnerabilities for the resolved lockfile at database revision `682e784be8a513f8c471c9aa86a2594de485ae3a`.
- A generated 1,000-file benchmark produced 2,000 units and 4,000 ICPs. One run took 0.17 seconds for core analysis on the development environment. Run `bundle exec ruby benchmark/project.rb 1000` to reproduce the dataset. The measurement excludes fixture creation and covers a synthetic dataset, with no claim about production Rails throughput or peak memory.
- Self-analysis completed across 15 files and 99 reported units, with 25 threshold violations.
- Ruby 3.3 and 4.0 jobs are configured in CI. Those Ruby versions and hosted GitHub Actions have not been verified locally.

## Remaining work

- Broader dependency ownership and resolution, including aliases, external gems, stdlib and framework namespaces, ancestor lookup and ambiguous targets.
- Broader Rails DSL coverage, inferred association targets, callbacks produced by the framework, and app-specific conventions.
- Unit correspondence across file moves and more granular per-path thresholds, explicit baseline policy exceptions, and changed-unit/impact-only reporting. Git mode currently preserves correctness by analyzing the complete project.
- More performance data from real medium Rails and large Ruby repositories, phase-level timing, peak memory measurements, and adapter index reuse. The adapter currently reads a fresh index for each investigation. No cache or parallel parser is implemented.
- Release metadata such as a public homepage and disclosure contact requires a repository destination. Additional integrations and experimental metrics remain outside this version.

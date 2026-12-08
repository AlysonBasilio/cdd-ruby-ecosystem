# Implementation status

## Published version

Version 0.1.0 of both gems is available under the MIT license on [GitHub](https://github.com/AlysonBasilio/cdd-ruby-ecosystem/releases/tag/v0.1.0) and on RubyGems for [cdd-ruby](https://rubygems.org/gems/cdd-ruby/versions/0.1.0) and [rubocop-cdd](https://rubygems.org/gems/rubocop-cdd/versions/0.1.0).

## 0.2.0 release candidate

| Phase | Deliverable |
| --- | --- |
| Research and architecture | Methodology, Ruby counting interpretations, parser ADR, acceptance criteria and limitations |
| Core analysis | Two versioned gems, configurable ICP profiles, source-located findings, CLI and Ruby API |
| Coupling detection | Namespaces, aliases, ancestors, ownership categories, occurrence and unique counting, unresolved and ambiguous evidence |
| RuboCop | Shared analysis, compatibility, suppression, cache invalidation and prepared index reuse |
| Ruby and Rails | Optional Rails DSL rules, common association inference and recorded callback declarations |
| Baselines and PRs | Explicit baseline snapshots and exceptions, move matching, changed and affected unit reports from working tree or index |
| Reporting | Text, JSON, Markdown, CSV and SARIF, per-scope metrics and distributions |
| Release preparation | Compatibility and packaging checks, dependency audit, reproducible benchmark script, release workflow, changelog and code of conduct |

## Verification and thresholds

All 30 tests and 151 assertions passed across Ruby 3.3.14, 3.4.8, and 4.0.10 with RuboCop 1.75.0 and 1.93.0. Core line coverage was 95.3% in each environment. Both packages built and installed locally. The installed CLI and plugin reported the same fixture score. The lockfile audit found no known vulnerabilities using advisory database revision `22ff3aca77ace01220222b600abf7bc763f6d0cb`.

Local self-analysis completed across 18 files and 134 reported units, with 35 threshold violations. `CDD::Scoring`, `CDD::CLI`, and `CDD::Index` contain the largest class totals. They centralize rule dispatch, command handling, and lexical resolution respectively. The rule-specific Rails logic is isolated in its own module. The checked-in baseline records existing scores at the configured limits. CI rejects new threshold violations without changing the limits or suppressing the existing findings.

The [benchmark results](benchmarks.md) document the analyzed datasets and environment. The parser, resolver, and package checks assess the tool’s behavior. They do not measure human comprehension, maintainability, or coding agent performance.

## Limitations and optional work

Ruby permits runtime definitions and rebindings, custom lookup, and autoload order that static analysis cannot infer reliably. Rails can calculate association classes, delegate targets, or callback chains at runtime. The analyzer exposes unresolved and ambiguous references and only counts documented static evidence. The index uses bounded graph traversal for cyclic ancestor relationships.

The additional RuboCop cops, persistent or parallel analysis, RBS and editor integrations, and HTML output are optional extensions in the roadmap. They are outside the 0.2.0 release candidate. Unit matching is conservative for classes with multiple reopenings, and Git mode still rebuilds each project snapshot. Empirical research into comprehension and AI effectiveness remains future work.

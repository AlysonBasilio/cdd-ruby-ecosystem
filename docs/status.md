# Implementation status

## Published version

Version 0.2.0 of both gems is available under the MIT license on [GitHub](https://github.com/AlysonBasilio/cdd-ruby-ecosystem/releases/tag/v0.2.0) and on RubyGems for [cdd-ruby](https://rubygems.org/gems/cdd-ruby/versions/0.2.0) and [rubocop-cdd](https://rubygems.org/gems/rubocop-cdd/versions/0.2.0).

## 0.2.0 capabilities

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

Unit matching is conservative for classes with multiple reopenings. Git analysis uses complete snapshots for correctness and can reuse a matching cached analysis.

## 0.3.0 release candidate

The completed roadmap extensions include seven focused RuboCop cops, persistent JSON result caching, deterministic worker scheduling, opt-in RBS evidence, a stdio language server with [editor setup](editor-integration.md), and script-free HTML reports.

The 38 tests and 199 assertions passed across Ruby 3.3.14, 3.4.8, and 4.0.10 with RuboCop 1.75.0 and 1.93.0. Core line coverage ranged from 95.7% to 95.9%. Both gems built and installed locally, and the installed language server completed a protocol session. The CLI self-analysis analyzed 23 files and 193 units. The baseline preserves the 51 existing violations under the current thresholds.

A [historical pilot](../research/results.md) examined the association between file ICPs and later edits in Solidus and Rails. The [prospective trial protocol](../research/study-protocol.md) describes how to evaluate comprehension and coding-agent performance. Those outcomes still require recruited participants or authorized agent trials with a fixed run budget, tasks, and independent grading.

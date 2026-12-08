# Cognitive-Driven Development for Ruby

CDD reports the constructs and internal relationships that contribute to a Ruby unit's Intrinsic Complexity Point (ICP) score. Each finding explains its weight and source location. A score is a starting point for design review.

The monorepo provides two gems. `cdd-ruby` provides the API and CLI. `rubocop-cdd` exposes the same analysis through `CDD/IntrinsicComplexity`.

## Try the local project

Use Ruby 3.3 or later and Bundler. Run these commands from the repository root.

```sh
bundle install
bundle exec cdd analyze --profile ruby
bundle exec cdd explain --format json gems/cdd-ruby/lib/cdd/scoring.rb
bundle exec rubocop --only CDD/IntrinsicComplexity
```

The example reports can exit with status 1 when a unit exceeds its threshold. Status 2 indicates incomplete analysis or a configuration or input error. The JSON response includes diagnostics on parse errors and an explicit `complete` flag. Code under analysis is parsed without being loaded.

## Ruby API

```ruby
require "cdd"

configuration = CDD::Configuration.load(".cdd.yml")
analyzer = CDD::Analyzer.new(configuration: configuration)
result = analyzer.analyze_project(root: Dir.pwd)
raise CDD::Error, result.diagnostics.inspect unless result.complete?
puts result.summary.total_icps
result.units.each { |unit| puts "#{unit.name}: #{unit.score} ICPs" }
```

Use `analyze_source`, `analyze_file`, `analyze_directory`, or `analyze_files` for the corresponding input type. A source-string analysis sees declarations in that string. File and collection analyses can use a wider index through `root:`. Configuration, Analyzer, Result, Unit, Finding, and Summary are the public API. Locations use 1-based lines and byte columns, zero-based byte offsets, and exclusive range ends.

## RuboCop

```yaml
plugins:
  - rubocop-cdd

CDD/IntrinsicComplexity:
  Enabled: true
  Severity: warning
  ConfigFile: .cdd.yml
  Thresholds:
    Class: 14
    Method: 7
```

Run from the chosen project root. The cop uses the current RuboCop source buffer, including stdin, and indexes project files using the core configuration. Standard RuboCop filtering applies to offense targets. Use CDD project globs to constrain the symbol index. Threshold overrides apply after standalone configuration. Suppress a finding with `# rubocop:disable CDD/IntrinsicComplexity` on the unit declaration or around it.

## Build and install locally

```sh
mkdir -p pkg
(cd gems/cdd-ruby && gem build cdd-ruby.gemspec -o ../../pkg/cdd-ruby-0.3.0.gem)
(cd gems/rubocop-cdd && gem build rubocop-cdd.gemspec -o ../../pkg/rubocop-cdd-0.3.0.gem)
gem install ./pkg/cdd-ruby-0.3.0.gem
gem install ./pkg/rubocop-cdd-0.3.0.gem
cdd version
```

See [methodology](docs/research.md), [configuration](docs/configuration.md), [rules and limitations](docs/rules.md), [architecture](docs/adr/0001-analysis.md), and [implementation status](docs/status.md).

For pull requests, `cdd analyze --changed-only --base origin/main` reports changed and affected units. Use `--staged` to compare the index with the base. See the [report format](docs/reporting.md), [changelog](CHANGELOG.md), and [release procedure](docs/releasing.md).

For local editor diagnostics, see [CDD language server setup](docs/editor-integration.md). For automated reviews, use the JSON or SARIF report and inspect rule findings before recommending refactors. Preserve behavior, test the change, and explain any tradeoff that increases coupling or complexity.

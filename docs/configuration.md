# Configuration

The CLI and cop look for `.cdd.yml` in the current working directory. Use `--config` or RuboCop's `ConfigFile` to select a different file. CLI overrides and cop threshold overrides take precedence over file settings. A malformed file, unknown option, or unsupported schema version fails validation.

```yaml
version: 1
profile: ruby
analysis:
  scopes: [class, module, method]
thresholds:
  class: 14
  method: 7
rules:
  metaprogramming:
    enabled: false
  internal_coupling:
    weight: 1.5
coupling:
  strategy: both
  report_unresolved: true
project:
  include: ['app/**/*.rb', 'lib/**/*.rb']
  exclude: ['vendor/**/*']
```

Built-in defaults are `original`, scopes class/module/method, and limits 10/10/7 (file 30, optional project limit). Set thresholds and weights to finite non-negative numbers. A score equal to its threshold passes. The Ruby and Rails profiles default to unique dependencies. The original profile defaults to occurrences. `both` scores unique dependencies and retains every reference in the report.

Project globs use Ruby filename matching relative to the project root. Explicit files bypass globs. The directory collector selects Ruby files with a `.rb` suffix. The default excludes vendor, node_modules, and .git, and hidden directories are outside default glob traversal.

`cdd config validate` checks the file. `cdd rules list` shows active weights. `cdd analyze --scope class,method --threshold 14` overrides scopes and their limits. Use text, JSON, Markdown, or SARIF output. SARIF locates threshold violations by declaration line and includes analysis errors as tool notifications.

## Baselines

Run `cdd baseline generate` to write `.cdd-baseline.json`, then commit it with the associated configuration. Use `cdd baseline compare` to inspect score and dependency changes and `cdd baseline check` to enforce policy. Policies include `new-violations` (default), `increases`, `noncompliant-increases`, `dependencies`, and `warn`. Comparisons require matching tool version, profile version, and configuration fingerprint. Paths and ordered declaration identities make renames and moves appear as removal and addition.

`cdd analyze --changed-only --base origin/main` records added, modified and deleted paths, including staged, unstaged and untracked changes. Renames appear as an old and new path. The current project is scored in full so symbol additions or removals can affect otherwise unchanged units. JSON exposes the change list and analysis mode. Use a committed baseline to enforce policy only on regressions.

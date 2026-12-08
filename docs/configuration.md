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

`cdd config validate` checks the file. `cdd rules list` shows active weights. `cdd analyze --scope class,method --threshold 14` overrides scopes and their limits. Use text, JSON, Markdown, CSV, or SARIF output. SARIF locates threshold violations by declaration line and includes analysis errors as tool notifications.

## Baselines

Run `cdd baseline generate` to write `.cdd-baseline.json`, then commit it with the associated configuration. Use `cdd baseline compare` to inspect score and dependency changes and `cdd baseline check` to enforce policy. Policies include `new-violations` (default), `increases`, `noncompliant-increases`, `dependencies`, and `warn`. Comparisons require matching tool version, profile version, and configuration fingerprint. Paths and ordered declaration identities make renames and moves appear as removal and addition.


## Path thresholds and baseline exceptions

```yaml
path_thresholds:
  "app/**/*.rb":
    class: 12
  "app/controllers/**/*.rb":
    class: 10
baseline:
  exceptions:
    - unit: '["app/controllers/orders_controller.rb","class","OrdersController",1]'
      policy: new-violations
      reason: Approved migration boundary. Review after removing the legacy API.
coupling:
  dependency_roots:
    external: [Stripe, "Vendor::Shared"]
    framework: [Hanami]
    stdlib: [Net]
```

The last matching pattern that specifies a scope overrides its default. The unit ID comes from JSON output. An exception applies only to its exact unit and policy, and the comparison still reports the change. Editing an exception does not invalidate the baseline score snapshot. A uniquely named class, module, or qualified method can match across file moves. Reopened or repeated declarations retain their original path-based IDs when a match would be ambiguous.

Use `cdd analyze --changed-only --base origin/main` to compare the base commit with the working tree, or add `--staged` to inspect only the Git index. The resolver sees all selected files in both snapshots. The report lists units whose source changed and untouched units whose score or dependency evidence changed. Exits depend on the reported units. The JSON `git` object includes the change statuses, removed unit IDs, and the pinned base commit. Project totals and metrics still describe the complete current snapshot. The historical comparison reads regular Ruby blobs using Git and applies the current selection rules. Git rename detection can recognize staged and tracked renames. Untracked destination files may appear as additions paired with deletions.

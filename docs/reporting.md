# Reporting

JSON schema version 1 retains the fields from the initial release. `tool_version`, `profile`, `profile_version`, and `configuration_fingerprint` identify the scoring rules. `complete` indicates whether all required Ruby sources parsed and diagnostics were empty. `diagnostics` identifies files and parser messages, with source locations when available.

`summary.total_icps` sums file contributions after the configured deduplication policy. File contributions appear once even when a finding also belongs to a class and method. `summary.files` counts successfully analyzed files. `summary.units` and `summary.violations` count the units in the report, including any overlapping scopes the caller requested. Git mode retains full-project file counts and ICPs, and limits unit and violation counts to changed and affected units.

A unit records an opaque ID, name, scope, file, declaration location, source fingerprint, score, threshold, amount exceeded, per-rule contributions, and findings. A finding reports byte columns and a byte range. The `references` array also retains zero-weight items and full occurrence counts. Dependency kinds are `class`, `module`, `core`, `stdlib`, `external`, `framework`, `ambiguous`, `unresolved`, and `rails_hook`. The last kind records symbol arguments to Rails hooks.

`metrics.scopes` gives the distribution for each selected scope, including median, nearest-rank 95th percentile, maximum, and the ten highest-scoring units. Compliance is the share of units at or below their configured threshold among units that have a threshold. Dependency frequencies count occurrences in each file once. The project score remains a sum of code characteristics and does not rank software quality.

Text and Markdown summarize scores and limits. The `explain` command additionally lists source-located findings and dependency evidence. SARIF reports threshold violations with tool notifications for diagnostics. CSV provides a flat unit table.

Use `--format html` for a standalone, printable report. It includes scope, score, threshold and status for every reported unit and displays parser diagnostics for incomplete reports. `cdd explain --format html` adds an expandable per-rule breakdown. The report works offline and contains no scripts.

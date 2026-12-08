# Security

Analyzed Ruby is parsed as text. CDD does not boot an application. The standalone configuration reader uses safe YAML without aliases or arbitrary object loading. Review repository configuration, dependency versions, and file inputs before running analysis in CI. Report suspected security issues privately to the maintainers once the repository has a disclosure channel.

Project input paths and symlink targets must stay within the selected project root. Directory scans do not recurse through symlinked directories. Git mode uses fixed, separate subprocess arguments and disables external diff helpers and the filesystem monitor. Reports remain local unless the caller chooses to share them.

For a GitHub report, prefer the repository’s private vulnerability reporting form when available. If the form is unavailable, use a verified private maintainer contact and avoid including secrets or exploitation details in a public issue.

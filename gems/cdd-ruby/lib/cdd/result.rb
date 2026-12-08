module CDD
  Finding = Data.define(
    :rule, :name, :category, :weight, :file, :line, :column, :end_line, :end_column,
    :start_offset, :length, :unit, :methodology, :message, :dependency, :resolution, :dependency_kind
  ) do
    def internal_dependency? = resolution == "resolved" && %w[class module].include?(dependency_kind)
  end

  Unit = Data.define(:id, :name, :scope, :file, :line, :column, :offset, :length, :source_fingerprint, :findings, :references, :threshold) do
    def score = findings.sum(&:weight)
    def violation? = threshold && score > threshold
    def exceeded_by = threshold ? [score - threshold, 0].max : nil
    def dependencies = references.filter_map { |f| f.dependency if f.internal_dependency? }.uniq.sort
    def contributions = findings.group_by(&:rule).transform_values { |items| items.sum(&:weight) }.sort.to_h

    def to_h
      super.merge(score: score, violation: !!violation?, exceeded_by: exceeded_by, dependencies: dependencies,
        unresolved_dependencies: references.select { |finding| %w[unresolved ambiguous].include?(finding.resolution) }.map(&:dependency).uniq.sort,
        contributions: contributions, dependency_occurrences: references.count(&:internal_dependency?),
        findings: findings.map(&:to_h), references: references.map(&:to_h))
    end
  end

  Summary = Data.define(:total_icps, :violations, :files, :units)
  Result = Data.define(:configuration, :units, :diagnostics, :summary, :metrics) do
    def complete? = diagnostics.empty?

    def to_h
      {
        schema_version: 1, tool_version: CDD::VERSION, profile: configuration.profile,
        profile_version: configuration.profile_version, configuration_fingerprint: configuration.fingerprint,
        complete: complete?, metrics: metrics, summary: summary.to_h, units: units.map(&:to_h), diagnostics: diagnostics
      }
    end
  end
end

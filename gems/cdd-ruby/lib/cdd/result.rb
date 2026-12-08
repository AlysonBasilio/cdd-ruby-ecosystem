module CDD
  Finding = Data.define(
    :rule, :name, :category, :weight, :file, :line, :column, :end_line, :end_column,
    :start_offset, :length, :unit, :methodology, :message, :dependency, :resolution
  )

  Unit = Data.define(:id, :name, :scope, :file, :line, :column, :offset, :length, :findings, :references, :threshold) do
    def score = findings.sum(&:weight)
    def violation? = threshold && score > threshold
    def dependencies = references.filter_map { |f| f.dependency if f.resolution == "resolved" }.uniq.sort
    def contributions = findings.group_by(&:rule).transform_values { |items| items.sum(&:weight) }.sort.to_h

    def to_h
      super.merge(score: score, violation: !!violation?, dependencies: dependencies,
        contributions: contributions, dependency_occurrences: references.count { |f| f.resolution == "resolved" },
        findings: findings.map(&:to_h), references: references.map(&:to_h))
    end
  end

  Summary = Data.define(:total_icps, :violations, :files, :units)
  Result = Data.define(:configuration, :units, :diagnostics, :summary) do
    def complete? = diagnostics.empty?

    def to_h
      {
        schema_version: 1, tool_version: CDD::VERSION, profile: configuration.profile,
        profile_version: configuration.profile_version, configuration_fingerprint: configuration.fingerprint,
        complete: complete?, summary: summary.to_h, units: units.map(&:to_h), diagnostics: diagnostics
      }
    end
  end
end

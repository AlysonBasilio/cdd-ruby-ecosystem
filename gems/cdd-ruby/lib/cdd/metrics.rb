module CDD
  module Metrics
    module_function

    def summarize(units, files, diagnostics)
      references = files.flat_map(&:references)
      frequencies = references.select(&:internal_dependency?).map(&:dependency).tally
      {
        scopes: units.group_by(&:scope).sort.to_h.transform_values { |group| distribution(group) },
        internal_reference_occurrences_by_component: frequencies.sort_by { |name, count| [-count, name] }.to_h,
        dependency_references_by_kind: references.map(&:dependency_kind).tally.sort.to_h,
        diagnostic_count: diagnostics.length,
        files_with_diagnostics: diagnostics.map { |row| row[:file] }.uniq.length
      }
    end

    def distribution(units)
      scores = units.map(&:score).sort
      count = scores.length
      middle = count / 2
      median = count.odd? ? scores[middle] : (scores[middle - 1] + scores[middle]).fdiv(2)
      limited = units.select(&:threshold)
      compliant = limited.count { |unit| !unit.violation? }
      {
        units: count, average: scores.sum.fdiv(count), median: median,
        percentile_95: scores[(count * 0.95).ceil - 1], maximum: scores.last,
        units_with_threshold: limited.size,
        compliance_percent: limited.empty? ? nil : (100.0 * compliant / limited.size),
        score_distribution: scores.tally,
        highest_scoring_units: units.sort_by { |unit| [-unit.score, unit.id] }.first(10).map do |unit|
          { id: unit.id, name: unit.name, score: unit.score }
        end
      }
    end
  end
end

module CDD
  module ProjectChanges
    module_function

    def analyze(analyzer, root:, base:, staged: false)
      commit = Git.revision(root, base)
      changes = Git.changes(root, commit, staged: staged)
      selected = analyzer.configuration.method(:selected_path?)
      previous = analyzer.analyze_snapshot(Git.sources(root, commit, &selected))
      current = staged ? analyzer.analyze_snapshot(Git.sources(root, &selected)) : analyzer.analyze_project(root: root)
      paths = changes.flat_map { |entry| entry.fetch(:paths) }.uniq.sort
      changed_paths = paths.to_h { |path| [path, true] }
      old = previous.units.to_h { |unit| [unit.id, unit] }
      new = current.units.to_h { |unit| [unit.id, unit] }
      statuses = current.units.filter_map do |unit|
        prior = old[unit.id]
        status = if changed_paths.key?(unit.file) &&
          (unit.scope == "file" || unit.source_fingerprint != prior&.source_fingerprint)
          "changed"
        elsif signature(unit) != signature(prior)
          "affected"
        end
        [unit.id, status] if status
      end.to_h
      units = current.units.select { |unit| statuses.key?(unit.id) }
      removed = previous.units.reject { |unit| new.key?(unit.id) }.map(&:id)
      diagnostics = current.diagnostics + previous.diagnostics.map { |item| item.merge(revision: commit) }
      metadata = { base: base, base_commit: commit, staged: staged, changed_files: paths,
        changes: changes, unit_statuses: statuses, removed_unit_ids: removed, analysis: "changed_and_affected_units" }
      [current.with(units: units.freeze, diagnostics: diagnostics.freeze,
        summary: current.summary.with(violations: units.count(&:violation?), units: units.size)), metadata]
    end

    def signature(unit)
      return unless unit

      [unit.score, unit.contributions, unit.references.map { |finding| [finding.dependency, finding.resolution, finding.dependency_kind] }]
    end
  end
end

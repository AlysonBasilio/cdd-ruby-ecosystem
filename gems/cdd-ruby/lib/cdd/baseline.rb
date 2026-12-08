require "tempfile"

module CDD
  module Baseline
    module_function

    def snapshot(result)
      raise Error, "Cannot baseline incomplete analysis" unless result.complete?
      {
        "version" => 1, "tool_version" => VERSION,
        "profile" => result.configuration.profile, "profile_version" => result.configuration.profile_version,
        "configuration" => result.configuration.fingerprint,
        "units" => result.units.to_h do |unit|
          [unit.id, { "name" => unit.name, "score" => unit.score, "violation" => !!unit.violation?,
            "dependencies" => unit.dependencies, "contributions" => unit.contributions }]
        end
      }
    end

    def write(path, result)
      data = JSON.pretty_generate(snapshot(result)) + "\n"
      Tempfile.create(".cdd-baseline", File.dirname(path)) do |file|
        file.write(data)
        file.flush
        File.rename(file.path, path)
      end
    end

    def compare(path, result)
      previous = JSON.parse(File.read(path))
      current = snapshot(result)
      unless previous.is_a?(Hash) && %w[version tool_version profile profile_version configuration].all? { |key| previous[key] == current[key] }
        raise Error, "Incompatible baseline. Review and regenerate it with this configuration."
      end
      before = previous.fetch("units")
      after = current.fetch("units")
      moves = moved_units(before, after)
      ((before.keys | after.keys) - moves.values).sort.filter_map do |id|
        previous_id = moves.fetch(id, id)
        old = before[previous_id]
        new = after[id]
        next if old == new && id == previous_id
        old_dependencies = old ? old.fetch("dependencies") : []
        new_dependencies = new ? new.fetch("dependencies") : []
        {
          id: id, previous_id: previous_id == id ? nil : previous_id, name: (new || old).fetch("name"), previous_score: old&.fetch("score"),
          current_score: new&.fetch("score"), previous_violation: !!old&.fetch("violation"),
          current_violation: !!new&.fetch("violation"),
          added_dependencies: new_dependencies - old_dependencies, removed_dependencies: old_dependencies - new_dependencies
        }
      end
    rescue JSON::ParserError, SystemCallError, KeyError, TypeError, NoMethodError => e
      raise Error, "Invalid baseline: #{e.message}"
    end
    def moved_units(before, after)
      before_by_name = before.keys.group_by { |id| move_key(id) }
      after_by_name = after.keys.group_by { |id| move_key(id) }
      (after.keys - before.keys).filter_map do |id|
        key = move_key(id)
        previous = before_by_name.fetch(key, [])
        next unless key && previous.one? && after_by_name.fetch(key).one?
        old = previous.first
        [id, old] unless after.key?(old)
      end.to_h
    end

    def move_key(id)
      _, scope, name, = JSON.parse(id)
      [scope, name] if %w[class module method].include?(scope) && !name.start_with?("#", ".")
    end
  end
end

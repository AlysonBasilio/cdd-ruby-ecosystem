module RuboCop
  module Cop
    module CDD
      class IntrinsicComplexity < Base
        def external_dependency_checksum
          root = Dir.pwd
          analyzer(root).project_fingerprint(root: root)
        end

        def on_new_investigation
          root = Dir.pwd
          @analysis ||= analyzer(root)
          @project ||= @analysis.prepare_project(root: root)
          result = @analysis.analyze_prepared_file(@project, path: processed_source.file_path,
            source: processed_source.raw_source)
          unless result.complete?
            diagnostic = result.diagnostics.first
            raise ::CDD::Error, "#{diagnostic[:file]}: #{diagnostic[:message]}"
          end
          result.units.each do |unit|
            message = offense_message(unit)
            next unless message && unit.offset
            buffer = processed_source.buffer
            # RuboCop Source::Range uses character offsets. Prism reports byte offsets.
            raw = processed_source.raw_source
            # Parser's source buffer normalizes CRLF.
            start = raw.byteslice(0, unit.offset).gsub("\r\n", "\n").length
            length = raw.byteslice(unit.offset, unit.length).gsub("\r\n", "\n").length
            range = Parser::Source::Range.new(buffer, start, start + length)
            add_offense(range, message: message)
          end
        end
        private

        def offense_message(unit)
          return if (target_scope && target_scope != unit.scope) || !unit.violation?

          detail = unit.contributions.map { |rule, score| "#{rule.tr('_', ' ')}: #{score}" }.join(", ")
          message = "#{unit.name} has #{unit.score} ICPs (maximum: #{unit.threshold})."
          detail.empty? ? message : "#{message} #{detail}."
        end

        def target_scope = nil

        def analyzer(root)
          config_path = cop_config["ConfigFile"]
          default_path = File.join(root, ".cdd.yml")
          config_path ||= default_path if File.file?(default_path)
          overrides = { "thresholds" => cop_config.fetch("Thresholds", {}).transform_keys { |key| key.to_s.downcase } }
          overrides["analysis"] = { "scopes" => [target_scope] } if target_scope
          setup = if config_path
            ::CDD::Configuration.load(File.expand_path(config_path, root), overrides: overrides)
          else
            ::CDD::Configuration.new(overrides)
          end
          ::CDD::Analyzer.new(configuration: setup)
        end
      end
    end
  end
end

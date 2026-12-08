require "optparse"
require "csv"
require_relative "../cdd"
require_relative "baseline"
require_relative "git"
require_relative "project_changes"
require_relative "sarif"
require_relative "html"

module CDD
  class CLI
    def self.run(args, out: $stdout, err: $stderr)
      new(out, err).run(args.dup)
    end

    def initialize(out, err)
      @out = out
      @err = err
      @options = { format: "text", baseline: ".cdd-baseline.json", policy: "new-violations" }
      @overrides = {}
    end

    def run(args)
      command = args.first&.start_with?("-") || args.empty? ? "analyze" : args.shift
      return @out.puts(VERSION) || 0 if %w[version --version].include?(command) || args == ["--version"]
      return @out.puts(options) || 0 if command == "help" || args.include?("--help") || args.include?("-h")
      action = args.shift if command == "baseline"
      options.parse!(args)
      config = configuration
      case command
      when "rules"
        raise Error, "Expected rules list or rules explain RULE" unless args == ["list"] ||
          (args.size == 2 && args.first == "explain" && Configuration::RULES.include?(args.last))
        rules = args.first == "list" ? Configuration::RULES : [args.last]
        rules.each { |rule| @out.puts("#{rule}: #{config.weight(rule).nil? ? 'disabled' : config.weight(rule)}") }
        0
      when "config"
        raise Error, "Expected config validate" unless args == ["validate"]
        @out.puts("Configuration valid")
        0
      when "analyze", "explain", "baseline"
        raise Error, "Expected baseline generate, compare, or check" if command == "baseline" && !%w[generate compare check].include?(action)
        raise Error, "Baseline commands require the complete project" if command == "baseline" && !args.empty?
        if @options[:threshold]
          @overrides["thresholds"] = config.scopes.to_h { |scope| [scope, @options[:threshold]] }
          @overrides["path_thresholds"] = {}
          config = configuration
        end
        analyzer = Analyzer.new(configuration: config, workers: @options.fetch(:workers, 1), cache: @options[:cache])
        if @options[:changed] || @options[:base] || @options[:staged]
          raise Error, "Git mode is available for analysis of the complete project" if command == "baseline" || !args.empty?
          base = @options.fetch(:base, "HEAD")
          result, metadata = ProjectChanges.analyze(analyzer, root: Dir.pwd, base: base, staged: @options[:staged] || false)
        else
          result = analyzer.analyze_project(paths: args.empty? ? nil : args)
        end
        return report(result, command == "explain", metadata) unless command == "baseline" && result.complete?

        baseline(action, result)
      else
        raise Error, "Unknown command #{command.inspect}. Run cdd help."
      end
    rescue Error, OptionParser::ParseError, SystemCallError => e
      @err.puts("cdd: #{e.message}")
      2
    end

    private

    def configuration
      path = @options[:config] || ".cdd.yml"
      if @options[:config] || File.exist?(path)
        Configuration.load(path, overrides: @overrides)
      else
        Configuration.new(@overrides)
      end
    end

    def options
      OptionParser.new do |parser|
        parser.banner = "Usage: cdd [analyze|explain|baseline|rules|config|version|help] [options] [paths]"
        parser.on("--config PATH") { |value| @options[:config] = value }
        parser.on("--profile NAME") { |value| @overrides["profile"] = value }
        parser.on("--scope NAME") { |value| @overrides["analysis"] = { "scopes" => value.split(",") } }
        parser.on("--threshold NUMBER", Float) { |value| @options[:threshold] = value }
        parser.on("--format FORMAT", %w[text json markdown sarif csv html]) { |value| @options[:format] = value }
        parser.on("--workers N", Integer) { |value| @options[:workers] = value }
        parser.on("--cache DIR") { |value| @options[:cache] = value }
        parser.on("--changed-only") { @options[:changed] = true }
        parser.on("--staged") { @options[:staged] = true }
        parser.on("--base REVISION") { |value| @options[:base] = value }
        parser.on("--baseline PATH") { |value| @options[:baseline] = value }
        parser.on("--policy POLICY", %w[new-violations increases noncompliant-increases dependencies warn]) { |value| @options[:policy] = value }
      end
    end

    def report(result, explain, metadata = nil)
      case @options[:format]
      when "sarif" then @out.puts(JSON.pretty_generate(SARIF.report(result)))
      when "html" then @out.puts(HTML.report(result, metadata: metadata, explain: explain))
      when "csv"
        table = CSV.new(@out)
        table << %w[file line name scope score threshold exceeded_by violation]
        result.units.each do |unit|
          table << [unit.file, unit.line, unit.name, unit.scope, unit.score, unit.threshold, unit.exceeded_by, !!unit.violation?]
        end
        result.diagnostics.each { |item| @err.puts("#{item[:file]}:#{item[:line]}:#{item[:column]}: #{item[:message]}") }
      when "json"
        payload = result.to_h
        payload[:git] = metadata if metadata
        @out.puts(JSON.pretty_generate(payload))
      when "text", "markdown"
        if @options[:format] == "markdown"
          @out.puts("# CDD report\n\n")
        end
        @out.puts("#{result.configuration.profile} v#{result.configuration.profile_version}: #{result.summary.total_icps} ICPs across #{result.summary.files} file(s)")
        @out.puts("Git changes from #{metadata[:base]}: #{metadata[:changed_files].size} file(s). Reporting changed and affected units.") if metadata
        result.units.each do |unit|
          @out.puts("#{unit.file}:#{unit.line}: #{unit.name} (#{unit.scope}) #{unit.score} ICPs#{unit.violation? ? " (limit #{unit.threshold}, exceeded by #{unit.exceeded_by})" : ""}")
          next unless explain
          (unit.findings | unit.references).sort_by(&:start_offset).each do |finding|
            @out.puts("  #{finding.line}:#{finding.column} +#{finding.weight} #{finding.message}")
          end
        end
        result.diagnostics.each { |item| @err.puts("#{item[:file]}:#{item[:line]}:#{item[:column]}: #{item[:message]}") }
      end
      return 2 unless result.complete?
      result.summary.violations.positive? ? 1 : 0
    end

    def baseline(action, result)
      path = @options[:baseline]
      if action == "generate"
        Baseline.write(path, result)
        @out.puts("Wrote #{path}")
        return 0
      end
      changes = Baseline.compare(path, result)
      @out.puts(JSON.pretty_generate(changes))
      return 0 if action == "compare"
      changes.any? do |change|
        exception = result.configuration.baseline_exceptions.any? do |entry|
          entry["unit"] == change[:id] && entry["policy"] == @options[:policy]
        end
        !exception && regression?(change)
      end ? 1 : 0
    end

    def regression?(change)
      increase = change[:current_score] && change[:current_score] > (change[:previous_score] || 0)
      case @options[:policy]
      when "new-violations" then change[:current_violation] && !change[:previous_violation]
      when "increases" then increase
      when "noncompliant-increases" then increase && change[:current_violation]
      when "dependencies" then change[:added_dependencies].any?
      when "warn" then false
      end
    end
  end
end

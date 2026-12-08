require "yaml"
require "json"
require "digest"

module CDD
  class Error < StandardError; end

  class Configuration
    ORIGINAL = %w[conditional iteration case_branch condition_clause exception_handling internal_coupling].freeze
    RUBY = %w[boolean_operator safe_navigation pattern_matching enumerable_iteration callable method_reference inheritance module_inclusion module_extension module_prepending dynamic_dispatch metaprogramming].freeze
    RAILS = %w[rails_association rails_callback rails_validation rails_scope rails_delegation rails_nested_attributes rails_concern_hook].freeze
    PROFILES = {
      "original" => ORIGINAL, "ruby" => ORIGINAL + RUBY,
      "rails" => ORIGINAL + RUBY + RAILS, "custom" => ORIGINAL + RUBY
    }.freeze
    RULES = (ORIGINAL + RUBY + RAILS).freeze
    SCOPES = %w[class module method file project].freeze
    DEFAULT_THRESHOLDS = { "class" => 10, "module" => 10, "method" => 7, "file" => 30 }.freeze

    MATCH_FLAGS = File::FNM_PATHNAME | File::FNM_EXTGLOB

    attr_reader :signature_patterns, :path_thresholds, :baseline_exceptions, :dependency_roots
    attr_reader :profile, :scopes, :thresholds, :strategy, :report_unresolved, :include_patterns, :exclude_patterns

    def self.load(path, overrides: {})
      data = YAML.safe_load_file(path, aliases: false, fallback: {})
      raise Error, "Configuration must be a mapping" unless data.is_a?(Hash)

      new(data.merge(overrides.transform_keys(&:to_s)) do |key, old, new|
        key != "path_thresholds" && old.is_a?(Hash) && new.is_a?(Hash) ? old.merge(new) : new
      end)
    rescue Psych::Exception, SystemCallError => e
      raise Error, e.message
    end

    def initialize(input = {})
      input = mapping(input, %w[version profile analysis thresholds rules coupling project path_thresholds baseline])
      raise Error, "Unsupported configuration version" unless input.fetch("version", 1) == 1

      @profile = input.fetch("profile", "original")
      raise Error, "Unknown profile #{@profile.inspect}" unless PROFILES.key?(@profile)

      analysis = mapping(input.fetch("analysis", {}), %w[scopes])
      @scopes = strings(analysis.fetch("scopes", %w[class module method]), "analysis.scopes").uniq.freeze
      raise Error, "Unknown or empty analysis scopes" if scopes.empty? || (scopes - SCOPES).any?

      @thresholds = DEFAULT_THRESHOLDS.merge(mapping(input.fetch("thresholds", {}), SCOPES))
      @thresholds.each { |key, value| number(value, key) }
      @thresholds.freeze
      @path_thresholds = path_limits(input.fetch("path_thresholds", {}))
      baseline = mapping(input.fetch("baseline", {}), %w[exceptions])
      @baseline_exceptions = exceptions(baseline.fetch("exceptions", []))

      coupling = mapping(input.fetch("coupling", {}), %w[strategy report_unresolved dependency_roots])
      @strategy = coupling.fetch("strategy", profile == "original" ? "occurrences" : "unique")
      raise Error, "Unknown coupling strategy" unless %w[unique occurrences both].include?(strategy)

      @report_unresolved = boolean(coupling.fetch("report_unresolved", true), "report_unresolved")
      roots = mapping(coupling.fetch("dependency_roots", {}), %w[stdlib external framework])
      @dependency_roots = roots.transform_values { |entries| strings(entries, "dependency_roots") }.freeze
      if (names = @dependency_roots.values.flatten).uniq != names
        raise Error, "Dependency roots must have one owner"
      end
      project = mapping(input.fetch("project", {}), %w[include exclude signatures])
      @signature_patterns = strings(project.fetch("signatures", []), "project.signatures")
      @include_patterns = strings(project.fetch("include", ["**/*.rb"]), "project.include")
      @exclude_patterns = strings(project.fetch("exclude", ["vendor/**/*", "node_modules/**/*", ".git/**/*"]), "project.exclude")

      rules = mapping(input.fetch("rules", {}), RULES)
      @weights = RULES.to_h do |rule|
        row = mapping(rules.fetch(rule, {}), %w[enabled weight])
        enabled = boolean(row.fetch("enabled", PROFILES.fetch(profile).include?(rule)), rule)
        weight = number(row.fetch("weight", 1), rule)
        [rule, enabled ? weight : nil]
      end.freeze
    end

    def weight(rule) = @weights.fetch(rule)
    def profile_version = signature_patterns.empty? ? 2 : 3

    def selected_path?(path)
      patterns = path.end_with?(".rbs") ? signature_patterns : include_patterns
      patterns.any? { |glob| File.fnmatch?(glob, path, MATCH_FLAGS) } &&
        exclude_patterns.none? { |glob| File.fnmatch?(glob, path, MATCH_FLAGS) }
    end

    def threshold(scope, path = nil)
      value = thresholds[scope]
      return value unless path

      path_thresholds.each do |glob, limits|
        value = limits.fetch(scope, value) if File.fnmatch?(glob, path, MATCH_FLAGS)
      end
      value
    end

    def fingerprint
      Digest::SHA256.hexdigest(JSON.generate([
        profile, profile_version, scopes.sort, thresholds.sort, strategy, report_unresolved,
        include_patterns.sort, exclude_patterns.sort, @weights.sort,
        path_thresholds.map { |pattern, limits| [pattern, limits.sort] }, dependency_roots.sort, signature_patterns.sort
      ]))
    end

    private

    def path_limits(entries)
      raise Error, "path_thresholds must be a mapping of globs" unless entries.is_a?(Hash) && entries.keys.all?(String)

      entries.to_h do |glob, limits|
        [glob, mapping(limits, SCOPES - ["project"]).transform_values { |limit| number(limit, glob) }.freeze]
      end.freeze
    end

    def exceptions(entries)
      raise Error, "baseline.exceptions must be an array" unless entries.is_a?(Array)

      entries.map do |entry|
        item = mapping(entry, %w[unit policy reason])
        unless item.keys.sort == %w[policy reason unit] && item.values.all? { |value| value.is_a?(String) && !value.strip.empty? }
          raise Error, "Each baseline exception requires unit, policy, and reason"
        end
        unless %w[new-violations increases noncompliant-increases dependencies].include?(item["policy"])
          raise Error, "Unknown baseline exception policy"
        end
        item.freeze
      end.freeze
    end

    def mapping(value, keys)
      raise Error, "Expected a configuration mapping" unless value.is_a?(Hash)
      value = value.transform_keys(&:to_s)
      unknown = value.keys - keys
      raise Error, "Unknown configuration keys: #{unknown.join(', ')}" unless unknown.empty?
      value
    end

    def strings(value, label)
      raise Error, "#{label} must be an array of strings" unless value.is_a?(Array) && value.all?(String)
      value.map { |item| item.dup.freeze }.freeze
    end

    def boolean(value, label)
      raise Error, "#{label} must be true or false" unless value == true || value == false
      value
    end

    def number(value, label)
      unless (value.is_a?(Integer) || value.is_a?(Float)) && value.finite? && value >= 0
        raise Error, "#{label} must be a finite non-negative number"
      end
      value
    end
  end
end

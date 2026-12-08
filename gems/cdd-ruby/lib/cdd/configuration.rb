require "yaml"
require "json"
require "digest"

module CDD
  class Error < StandardError; end

  class Configuration
    ORIGINAL = %w[conditional iteration case_branch condition_clause exception_handling internal_coupling].freeze
    RUBY = %w[boolean_operator safe_navigation pattern_matching enumerable_iteration callable method_reference inheritance module_inclusion module_extension module_prepending dynamic_dispatch metaprogramming].freeze
    RAILS = %w[rails_association rails_callback rails_validation rails_scope].freeze
    PROFILES = {
      "original" => ORIGINAL, "ruby" => ORIGINAL + RUBY,
      "rails" => ORIGINAL + RUBY + RAILS, "custom" => ORIGINAL + RUBY
    }.freeze
    RULES = (ORIGINAL + RUBY + RAILS).freeze
    SCOPES = %w[class module method file project].freeze
    DEFAULT_THRESHOLDS = { "class" => 10, "module" => 10, "method" => 7, "file" => 30 }.freeze

    attr_reader :profile, :scopes, :thresholds, :strategy, :report_unresolved, :include_patterns, :exclude_patterns

    def self.load(path, overrides: {})
      data = YAML.safe_load_file(path, aliases: false, fallback: {})
      raise Error, "Configuration must be a mapping" unless data.is_a?(Hash)

      new(data.merge(overrides.transform_keys(&:to_s)) do |_, old, new|
        old.is_a?(Hash) && new.is_a?(Hash) ? old.merge(new) : new
      end)
    rescue Psych::Exception, SystemCallError => e
      raise Error, e.message
    end

    def initialize(input = {})
      input = mapping(input, %w[version profile analysis thresholds rules coupling project])
      raise Error, "Unsupported configuration version" unless input.fetch("version", 1) == 1

      @profile = input.fetch("profile", "original")
      raise Error, "Unknown profile #{@profile.inspect}" unless PROFILES.key?(@profile)

      analysis = mapping(input.fetch("analysis", {}), %w[scopes])
      @scopes = strings(analysis.fetch("scopes", %w[class module method]), "analysis.scopes").uniq.freeze
      raise Error, "Unknown or empty analysis scopes" if scopes.empty? || (scopes - SCOPES).any?

      @thresholds = DEFAULT_THRESHOLDS.merge(mapping(input.fetch("thresholds", {}), SCOPES))
      @thresholds.each { |key, value| number(value, key) }
      @thresholds.freeze

      coupling = mapping(input.fetch("coupling", {}), %w[strategy report_unresolved])
      @strategy = coupling.fetch("strategy", profile == "original" ? "occurrences" : "unique")
      raise Error, "Unknown coupling strategy" unless %w[unique occurrences both].include?(strategy)

      @report_unresolved = boolean(coupling.fetch("report_unresolved", true), "report_unresolved")
      project = mapping(input.fetch("project", {}), %w[include exclude])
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
    def profile_version = 1

    def fingerprint
      Digest::SHA256.hexdigest(JSON.generate([
        profile, profile_version, scopes.sort, thresholds.sort, strategy, report_unresolved,
        include_patterns.sort, exclude_patterns.sort, @weights.sort
      ]))
    end

    private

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

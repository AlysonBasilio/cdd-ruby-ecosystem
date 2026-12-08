require "lint_roller"
require_relative "version"

module RuboCop
  module CDD
    class Plugin < LintRoller::Plugin
      def about
        LintRoller::About.new(name: "rubocop-cdd", version: VERSION,
          homepage: "https://rubygems.org/gems/rubocop-cdd",
          description: "Report intrinsic complexity in Ruby code")
      end

      def supported?(context)
        context.engine == :rubocop
      end

      def rules(_context)
        LintRoller::Rules.new(type: :path, config_format: :rubocop,
          value: File.expand_path("../../../config/default.yml", __dir__))
      end
    end
  end
end

require_relative "lib/rubocop/cdd/version"

Gem::Specification.new do |spec|
  spec.name = "rubocop-cdd"
  spec.version = RuboCop::CDD::VERSION
  spec.summary = "RuboCop integration for Cognitive-Driven Development"
  spec.authors = ["CDD Ruby contributors"]
  spec.license = "MIT"
  spec.homepage = "https://github.com/AlysonBasilio/cdd-ruby-ecosystem"
  spec.required_ruby_version = ">= 3.3"
  spec.files = Dir.chdir(__dir__) { Dir["lib/**/*.rb", "config/*.yml", "README.md", "LICENSE"] }
  spec.metadata = { "default_lint_roller_plugin" => "RuboCop::CDD::Plugin" }
  spec.add_dependency "cdd-ruby", "~> 0.1.0"
  spec.add_dependency "lint_roller", "~> 1.1"
  spec.add_dependency "rubocop", ">= 1.75", "< 2"
end

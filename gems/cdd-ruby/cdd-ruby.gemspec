require_relative "lib/cdd/version"

Gem::Specification.new do |spec|
  spec.name = "cdd-ruby"
  spec.version = CDD::VERSION
  spec.summary = "Explainable intrinsic complexity analysis for Ruby"
  spec.authors = ["CDD Ruby contributors"]
  spec.license = "MIT"
  spec.homepage = "https://github.com/AlysonBasilio/cdd-ruby-ecosystem"
  spec.required_ruby_version = ">= 3.3"
  spec.files = Dir.chdir(__dir__) { Dir["lib/**/*.rb", "exe/cdd", "exe/cdd-lsp", "README.md", "LICENSE"] }
  spec.bindir = "exe"
  spec.executables = ["cdd", "cdd-lsp"]
  spec.add_dependency "prism", "~> 1.0"
  spec.add_dependency "csv", "~> 3.3"
  spec.add_dependency "rbs", "~> 3.8"
end

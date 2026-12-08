require "cdd"
require "cdd/git"
require "cdd/project_changes"

root, file, base = ARGV
abort "Usage: bundle exec ruby benchmark/workflow.rb ROOT FILE [BASE]" unless root && file

def measure
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  result = yield
  [result, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(3)]
end

analyzer = CDD::Analyzer.new(configuration: CDD::Configuration.new(profile: "rails"))
raw = File.binread(File.join(root, file))
prepared, prepare_seconds = measure { analyzer.prepare_project(root: root) }
warm, warm_seconds = measure { analyzer.analyze_prepared_file(prepared, path: file, source: raw) }
cold, cold_seconds = measure { analyzer.analyze_file(file, root: root) }
abort "File scores differ across prepared and fresh analyses" unless warm.complete? && cold.complete? && warm.to_h == cold.to_h

git_result, git_seconds = measure do
  CDD::ProjectChanges.analyze(analyzer, root: root, base: base || "HEAD")
end
result, metadata = git_result
abort result.diagnostics.inspect unless result.complete?

puts JSON.pretty_generate({ prepare_seconds: prepare_seconds,
  prepared_file_seconds: warm_seconds, fresh_file_seconds: cold_seconds,
  git_compare_seconds: git_seconds, changed_files: metadata[:changed_files].length,
  reported_units: result.units.length })

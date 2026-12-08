require "coverage"

Coverage.start(lines: true)
require "minitest"
Dir.glob("gems/cdd-ruby/test/*_test.rb").sort.each { |file| require_relative "../#{file}" }

Minitest.after_run do
  results = Coverage.result.select { |path, _| path.include?("/gems/cdd-ruby/lib/") }
  lines = results.values.flat_map { |data| data.fetch(:lines).compact }
  covered = lines.count(&:positive?)
  rate = lines.empty? ? 0 : (100.0 * covered / lines.size)
  puts format("Core line coverage: %.1f%% (%d/%d)", rate, covered, lines.size)
  abort "Core line coverage below 95%" if rate < 95
end

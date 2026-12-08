require "benchmark"
require "fileutils"
require "tmpdir"
require "cdd"

count = Integer(ARGV.fetch(0, "1000"))
Dir.mktmpdir do |root|
  count.times do |number|
    dependency = (number + 1) % count
    File.write(File.join(root, "unit_#{number}.rb"), <<~RUBY)
      class Unit#{number}
        def call(ready, allowed)
          Unit#{dependency}.new if ready && allowed
        end
      end
    RUBY
  end
  result = nil
  seconds = Benchmark.realtime { result = CDD::Analyzer.new.analyze_project(root: root) }
  abort result.diagnostics.inspect unless result.complete?
  puts "#{result.summary.files} files, #{result.summary.units} units, #{result.summary.total_icps} ICPs, #{seconds.round(3)} s"
end

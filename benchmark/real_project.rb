require "cdd"

timer = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
seconds = Hash.new(0.0)
instrument = lambda do |owner, method, label|
  owner.prepend(Module.new do
    define_method(method) do |*args, **kwargs, &block|
      started = timer.call
      super(*args, **kwargs, &block)
    ensure
      seconds[label] += timer.call - started
    end
  end)
end

instrument.call(Prism.singleton_class, :parse, :parse)
instrument.call(CDD::Index, :initialize, :index)
instrument.call(CDD::Index, :lookup, :resolve)
instrument.call(CDD::Scoring, :analyze, :score)

root, profile = ARGV
abort "Usage: bundle exec ruby benchmark/real_project.rb ROOT [PROFILE]" unless root
config = CDD::Configuration.new(profile: profile || "ruby")
started = timer.call
result = CDD::Analyzer.new(configuration: config).analyze_project(root: root)
elapsed = timer.call - started
peak = File.readlines("/proc/self/status").find { |line| line.start_with?("VmHWM:") }&.split&.at(1) if File.file?("/proc/self/status")
puts JSON.pretty_generate({
  ruby: RUBY_DESCRIPTION, prism: Prism::VERSION, tool: CDD::VERSION,
  profile: config.profile, profile_version: config.profile_version, elapsed_seconds: elapsed.round(3),
  phase_seconds: seconds.transform_values { |time| time.round(3) }, peak_rss_kib: peak&.to_i,
  files_per_second: (result.summary.files / elapsed).round(1), complete: result.complete?,
  summary: result.summary.to_h, diagnostics: result.diagnostics.first(10)
})
exit 2 unless result.complete?

require "rake/testtask"
require "rake"

Rake::TestTask.new(:test) do |task|
  task.pattern = "gems/*/test/*_test.rb"
end
task default: :test

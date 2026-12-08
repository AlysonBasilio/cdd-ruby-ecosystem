require "minitest/autorun"
require "open3"
require "tmpdir"
require "cdd/cli"
require "stringio"

class RuboCopIntegrationTest < Minitest::Test
  SOURCE = <<~RUBY
    class Café
      def process
        return if Payment.ready?
        work
      end
    end
  RUBY

  def run_cop(root, source = nil, cache: false)
    args = %w[rubocop --only CDD/IntrinsicComplexity --format json]
    args.concat(["--cache", cache.to_s])
    args.concat(source ? ["--stdin", "work.rb"] : ["work.rb"])
    stdout, stderr, status = Open3.capture3({ "RUBOCOP_CACHE_ROOT" => File.join(root, "cache") }, *args, stdin_data: source || "", chdir: root)
    assert_includes [0, 1], status.exitstatus, stderr
    [JSON.parse(stdout).fetch("files").first.fetch("offenses"), status.exitstatus]
  end

  def test_focused_cops_use_core_scope_and_rule_scores
    Dir.mktmpdir do |root|
      File.write(File.join(root, ".cdd.yml"), "profile: rails\n")
      File.write(File.join(root, "payment.rb"), "class Payment; end")
      File.write(File.join(root, "work.rb"), <<~RUBY)
        module Support
          run if ready
        end
        class Example
          before_save :check
          def check
            define_method(:other) {}
            Payment.call if ready
          end
        end
      RUBY
      File.write(File.join(root, ".rubocop.yml"), <<~YAML)
        plugins: [rubocop-cdd]
        AllCops:
          NewCops: disable
        CDD/IntrinsicComplexity:
          Enabled: false
        CDD/FileComplexity:
          Enabled: true
          Thresholds:
            File: 1
        CDD/MethodComplexity:
          Enabled: true
          Thresholds:
            Method: 1
        CDD/ClassComplexity:
          Enabled: true
          Thresholds:
            Class: 1
        CDD/ModuleComplexity:
          Enabled: true
          Thresholds:
            Module: 1
        CDD/InternalCoupling:
          Enabled: true
          Maximum: 0
        CDD/RailsComplexity:
          Enabled: true
          Maximum: 0
        CDD/MetaprogrammingComplexity:
          Enabled: true
          Maximum: 0
      YAML
      args = %w[rubocop --only CDD --format json --cache false work.rb]
      stdout, stderr, status = Open3.capture3(*args, chdir: root)
      assert_equal 1, status.exitstatus, stderr
      offenses = JSON.parse(stdout).dig("files", 0, "offenses")
      messages = offenses.to_h { |item| item.values_at("cop_name", "message") }
      assert_equal %w[CDD/ClassComplexity CDD/FileComplexity CDD/InternalCoupling CDD/MetaprogrammingComplexity CDD/MethodComplexity CDD/ModuleComplexity CDD/RailsComplexity], messages.keys.sort
      assert_includes messages.fetch("CDD/MethodComplexity"), "4 ICPs"
      assert_includes messages.fetch("CDD/RailsComplexity"), "1 ICPs"
    end
  end

  def test_index_changes_invalidate_rubocop_cache
    Dir.mktmpdir do |root|
      File.write(File.join(root, ".rubocop.yml"), <<~YAML)
        plugins: [rubocop-cdd]
        AllCops:
          NewCops: disable
        CDD/IntrinsicComplexity:
          Thresholds:
            Class: 2
      YAML
      File.write(File.join(root, "work.rb"), SOURCE)
      assert_empty run_cop(root, cache: true).first
      File.write(File.join(root, "payment.rb"), "class Payment; end\n")
      offenses, status = run_cop(root, cache: true)
      assert_equal 1, status
      assert_equal 1, offenses.length
    end
  end

  def test_core_score_parity_and_inline_suppression
    Dir.mktmpdir do |root|
      File.write(File.join(root, ".rubocop.yml"), <<~YAML)
        plugins: [rubocop-cdd]
        AllCops:
          NewCops: disable
        CDD/IntrinsicComplexity:
          Thresholds:
            Class: 2
      YAML
      File.write(File.join(root, "payment.rb"), "class Payment; end\n")
      File.write(File.join(root, "work.rb"), SOURCE)
      result = CDD::Analyzer.new.analyze_project(root: root, paths: ["work.rb"])
      score = result.units.find { |unit| unit.scope == "class" }.score
      out, err = StringIO.new, StringIO.new
      Dir.chdir(root) do
        assert_equal 0, ::CDD::CLI.run(%w[analyze --format json work.rb], out: out, err: err), err.string
      end
      cli_unit = JSON.parse(out.string).fetch("units").find { |unit| unit.fetch("scope") == "class" }
      assert_equal score, cli_unit.fetch("score")
      assert_equal ["Payment"], cli_unit.fetch("dependencies")
      offenses, status = run_cop(root)
      assert_equal 1, status
      assert_equal 1, offenses.length
      assert_includes offenses.first.fetch("message"), "Café has #{score} ICPs"
      assert_equal 7, offenses.first.dig("location", "start_column")
      offenses, status = run_cop(root, SOURCE.sub("class Café", "class Café # rubocop:disable CDD/IntrinsicComplexity"))
      assert_equal 0, status
      assert_empty offenses
    end
  end
end

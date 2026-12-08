require "minitest/autorun"
require "open3"
require "tmpdir"
require "cdd"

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

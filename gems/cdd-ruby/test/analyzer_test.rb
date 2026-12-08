require "minitest/autorun"
require "tmpdir"
require "stringio"
require "cdd"
require "cdd/cli"

class AnalyzerTest < Minitest::Test
  def analyze(source, **options)
    config = CDD::Configuration.new(options)
    CDD::Analyzer.new(configuration: config).analyze_source(source)
  end

  def test_handora_and_ternary_golden_scores
    directory = File.join(__dir__, "fixtures")
    actual = analyze(File.read(File.join(directory, "decisions.rb")))
    assert actual.complete?
    assert_equal JSON.parse(File.read(File.join(directory, "decisions.json"))),
      actual.units.to_h { |unit| [unit.name, unit.score] }
    assert_equal 9, actual.summary.total_icps
  end

  def test_project_index_counts_references_and_preserves_unresolved
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "catalog.rb"), "module Shop; class Catalog; end; end")
      File.write(File.join(dir, "order.rb"), <<~RUBY)
        module Shop
          class Order
            def submit(category: Catalog.new)
              Catalog.call(category)
              Unknown.call
            end
          end
        end
      RUBY
      config = CDD::Configuration.new(profile: "ruby", coupling: { strategy: "both" })
      result = CDD::Analyzer.new(configuration: config).analyze_project(root: dir, paths: ["order.rb"])
      method = result.units.find { |unit| unit.scope == "method" }
      assert result.complete?
      assert_equal 1, method.score
      assert_equal ["Shop::Catalog"], method.dependencies
      assert_equal 2, method.to_h.fetch(:dependency_occurrences)
      assert_equal ["Unknown"], method.references.filter_map { |f| f.dependency if f.resolution == "unresolved" }
      assert_equal(5, method.references.last.line)
    end
  end

  def test_nested_and_reopened_units_do_not_inflate_project_total
    result = analyze(<<~RUBY, analysis: { scopes: %w[class method file project] })
      class Outer
        def one; act if ready; end
        class Inner
          def self.two; return unless ready; end
        end
      end
      class Outer; end
    RUBY
    assert_equal [2, 0], result.units.select { |unit| unit.name == "Outer" }.map(&:score)
    assert_equal 4, result.summary.total_icps
    assert_equal 4, result.units.find { |unit| unit.scope == "project" }.score
    assert_equal result.units.map(&:id).uniq, result.units.map(&:id)
    assert_includes result.units.map(&:name), "Outer::Inner.two"
  end

  def test_qualified_declaration_does_not_inherit_lexical_parent
    result = analyze(<<~RUBY)
      module A
        class Service; end
        class Nested
          def check; Service.call; end
        end
      end
      class A::Qualified
        def check; Service.call; end
      end
    RUBY
    nested, qualified = result.units.select { |unit| unit.scope == "method" }
    assert_equal ["A::Service"], nested.dependencies
    assert_empty qualified.dependencies
    assert_equal "unresolved", qualified.references.first.resolution
  end

  def test_ruby_and_rails_rules
    result = analyze(<<~RUBY, profile: "rails")
      class Customer; end
      class Order < ApplicationRecord
        belongs_to :buyer, class_name: "Customer"
        before_save :run
        validates :name, presence: true
        def run(value)
          case value
          in [first]
            [first].map(&:to_s)
          end
          value&.public_send(:run)
        end
      end
    RUBY
    order = result.units.find { |unit| unit.name == "Order" }
    assert_equal ["Customer"], order.dependencies
    assert_equal %w[dynamic_dispatch enumerable_iteration inheritance internal_coupling method_reference pattern_matching rails_association rails_callback rails_validation safe_navigation], order.contributions.keys
    assert_equal 10, order.score
  end

  def test_invalid_configuration_and_source
    assert_raises(CDD::Error) { CDD::Configuration.new(thresholds: { method: -1 }) }
    assert_raises(CDD::Error) { CDD::Configuration.new(rules: { missing: { weight: 1 } }) }
    result = analyze("class Broken\n")
    refute result.complete?
    assert_empty result.units
    assert_equal "(source)", result.diagnostics.first.fetch(:file)
  end

  def test_cli_machine_output_and_error_status
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        File.write("broken.rb", "class Broken\n")
        out, err = StringIO.new, StringIO.new
        assert_equal 2, CDD::CLI.run(%w[analyze --format json], out: out, err: err)
        assert_equal false, JSON.parse(out.string).fetch("complete")
        assert_empty err.string
      end
    end
  end

  def test_sarif_reports_a_violation_at_its_declaration
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        File.write("with spaces.rb", "class Example; def execute; work if ready; end; end")
        out, err = StringIO.new, StringIO.new
        assert_equal 1, CDD::CLI.run(%w[analyze --scope class --threshold 1 --format sarif], out: out, err: err)
        run = JSON.parse(out.string).fetch("runs").first
        assert run.fetch("invocations").first.fetch("executionSuccessful")
        location = run.fetch("results").first.fetch("locations").first.fetch("physicalLocation")
        assert_equal "with%20spaces.rb", location.dig("artifactLocation", "uri")
        assert_equal 1, location.dig("region", "startLine")
      end
    end
  end

  def test_baseline_detects_regression_and_rejects_incompatible_config
    Dir.mktmpdir do |dir|
      path = File.join(dir, "baseline.json")
      source = "class Sample; def check; perform; end; end"
      CDD::Baseline.write(path, analyze(source))
      changes = CDD::Baseline.compare(path, analyze(source.sub("perform", "perform if ready")))
      assert_equal [0, 2], changes.first.values_at(:previous_score, :current_score)
      assert_raises(CDD::Error) { CDD::Baseline.compare(path, analyze(source, profile: "ruby")) }
    end
  end

  def test_symlink_cannot_read_outside_project
    Dir.mktmpdir do |parent|
      root = File.join(parent, "project")
      Dir.mkdir(root)
      outside = File.join(parent, "outside.rb")
      File.write(outside, "class Outside; end")
      File.symlink(outside, File.join(root, "link.rb"))
      assert_raises(CDD::Error) { CDD::Analyzer.new.analyze_project(root: root) }
    end
  end

  def test_multibyte_spans_are_byte_offsets
    result = analyze("class Café; def open; return if fermé; end; end")
    finding = result.units.find { |unit| unit.scope == "method" }.findings.first
    assert_equal "if", "class Café; def open; return if fermé; end; end".byteslice(finding.start_offset, finding.length)
  end
end

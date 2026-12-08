require "minitest/autorun"
require "tmpdir"
require "stringio"
require "cdd/cli"

class ExtendedAnalysisTest < Minitest::Test
  def test_alias_ancestors_and_classifications
    result = CDD::Analyzer.new(configuration: CDD::Configuration.new(coupling: {
      dependency_roots: { external: ["ThirdParty"] }
    })).analyze_source(<<~RUBY)
      class Base
        class Resource; end
      end
      class Other; end
      AliasOne = Base
      AliasTwo = AliasOne
      Conflict = Base
      Conflict = Other
      class Child < AliasTwo
        def perform
          Resource.call
          ThirdParty::Client.call
          JSON.parse("")
          Rails.root
          String.new
          Conflict.call
        end
      end
    RUBY
    child = result.units.find { |unit| unit.name == "Child#perform" }
    assert_equal ["Base::Resource"], child.dependencies
    assert_equal %w[class external stdlib framework core ambiguous], child.references.map(&:dependency_kind)
    assert_equal 1, child.score
  end

  def test_namespaced_rails_inference_and_dynamic_association
    config = CDD::Configuration.new(profile: "rails")
    result = CDD::Analyzer.new(configuration: config).analyze_source(<<~RUBY)
      module Store
        class Category; end
        class Item; end
        class Order < ApplicationRecord
          belongs_to :item
          has_many :categories
          belongs_to :owner, polymorphic: true
          has_many :others, through: :something
          accepts_nested_attributes_for :categories
          delegate :name, to: :item
          around_save :log
        end
      end
    RUBY
    order = result.units.find { |unit| unit.name == "Store::Order" }
    assert_equal %w[Store::Category Store::Item], order.dependencies
    assert_equal 1, order.contributions["rails_nested_attributes"]
    assert_equal 1, order.contributions["rails_delegation"]
    assert order.references.any? { |finding| finding.dependency == "(dynamic association)" }
    assert order.references.any? { |finding| finding.dependency == "Store::Order#log" }
  end

  def test_path_limits_and_documented_baseline_exception
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        Dir.mkdir("app")
        File.write(".cdd.yml", <<~YAML)
          path_thresholds:
            '**/*.rb':
              class: 3
            'app/**/*.rb':
              class: 1
          baseline:
            exceptions:
              - unit: '["app/order.rb","class","Order",1]'
                policy: new-violations
                reason: Approved complexity for the integration boundary
        YAML
        File.write("app/order.rb", "class Order; end")
        assert_equal 0, cli("baseline", "generate").first
        File.write("app/order.rb", "class Order; run if ready; end")
        status, output = cli("baseline", "check")
        assert_equal 0, status
        assert JSON.parse(output).first.fetch("current_violation")
        assert_equal 1, cli("baseline", "check", "--policy", "increases").first
        assert_equal 1, cli("analyze").first
        assert_equal 0, cli("analyze", "--threshold", "2").first
      end
    end
  end

  def test_git_reports_unchanged_code_affected_by_a_new_symbol
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        CDD::Git.git(root, "init", "-q")
        File.write("order.rb", "class Order; def check; Payment.ready?; end; end")
        File.write("irrelevant.rb", "class Unrelated; end")
        CDD::Git.git(root, "add", ".")
        CDD::Git.git(root, "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "Initial fixture")
        File.write("payment.rb", "class Payment; end")
        status, output = cli("analyze", "--changed-only", "--format", "json")
        assert_equal 0, status
        data = JSON.parse(output)
        assert_equal ["Order", "Order#check", "Payment"], data.fetch("units").map { |unit| unit.fetch("name") }
        assert_equal %w[affected affected changed], data.dig("git", "unit_statuses").values
        _, staged_output = cli("analyze", "--staged", "--format", "json")
        assert_empty JSON.parse(staged_output).fetch("units")
      end
    end
  end

  def test_git_excludes_untouched_methods_in_an_edited_file
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        CDD::Git.git(root, "init", "-q")
        original = "class Order; def submit = pay; def other = wait; end"
        File.write("order.rb", original)
        CDD::Git.git(root, "add", ".")
        CDD::Git.git(root, "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "Initial fixture")
        File.write("order.rb", original.sub("= pay", "= pay_now"))
        status, output = cli("analyze", "--changed-only", "--format", "json")
        assert_equal 0, status
        data = JSON.parse(output)
        assert_equal %w[Order Order#submit], data.fetch("units").map { |unit| unit.fetch("name") }
        assert_equal %w[changed changed], data.dig("git", "unit_statuses").values
      end
    end
  end

  def test_baseline_matches_a_unique_declaration_across_a_file_move
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        File.write("from.rb", "class Order; run if ready; end")
        assert_equal 0, cli("baseline", "generate").first
        File.rename("from.rb", "to.rb")
        status, output = cli("baseline", "compare")
        assert_equal 0, status
        change = JSON.parse(output).fetch(0)
        assert_equal '["from.rb","class","Order",1]', change.fetch("previous_id")
        assert_equal '["to.rb","class","Order",1]', change.fetch("id")
        assert_equal change.fetch("previous_score"), change.fetch("current_score")
      end
    end
  end

  def test_prepared_snapshot_handles_changed_buffer_and_replacement_of_a_parse_error
    Dir.mktmpdir do |root|
      File.write(File.join(root, "order.rb"), "class Order")
      File.write(File.join(root, "payment.rb"), "class Payment; end")
      analyzer = CDD::Analyzer.new
      project = analyzer.prepare_project(root: root)
      result = analyzer.analyze_prepared_file(project, path: "order.rb",
        source: "class Order; def submit = Payment.call; end")
      assert result.complete?
      assert_equal ["Payment"], result.units.find { |unit| unit.scope == "method" }.dependencies
      unchanged = analyzer.analyze_prepared_file(project, path: "payment.rb", source: "class Payment; end")
      refute unchanged.complete?
    end
  end

  def test_scopes_and_scoring_are_deterministic_for_reopened_and_anonymous_classes
    source = <<~RUBY
      class Outer
        class << self
          def check = :ok
        end
        Anonymous = Class.new do
          def perform
            items.each do
              while ready
                invoke if active
              end
            end
          end
        end
      end
      class Outer
        def again = public_send(:check)
      end
    RUBY
    analyzer = CDD::Analyzer.new(configuration: CDD::Configuration.new(profile: "ruby"))
    result = analyzer.analyze_source(source)
    assert_equal result.to_h, analyzer.analyze_source(source).to_h
    assert_equal 2, result.units.count { |unit| unit.name == "Outer" }
    assert_equal 0, result.units.find { |unit| unit.name == "Outer.check" }.score
    assert_equal 5, result.units.find { |unit| unit.name == "Outer#perform" }.score
    assert_equal 1, result.units.find { |unit| unit.name == "Outer#again" }.score
    assert_equal 0, analyzer.analyze_source("").summary.total_icps
  end

  def test_project_metrics_distinguish_scopes_and_csv_output
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        File.write("order.rb", "class Order; def purchase; run if ready; end; end")
        status, output = cli("analyze", "--format", "json")
        assert_equal 0, status
        data = JSON.parse(output)
        assert_equal 2, data.dig("summary", "total_icps")
        assert_equal 2, data.dig("metrics", "scopes", "method", "median")
        assert_equal 1, data.dig("metrics", "scopes", "class", "units_with_threshold")
        _, csv = cli("analyze", "--format", "csv")
        assert_equal "Order", CSV.parse(csv, headers: true).first.fetch("name")
      end
    end
  end

  def test_configuration_validation_rejects_unknown_values_and_conflicting_roots
    errors = [
      { version: 3 }, { profile: "absent" }, { analysis: { scopes: [] } },
      { project: { include: "app" } }, { coupling: { report_unresolved: 1 } },
      { coupling: { strategy: "approximate" } },
      { coupling: { dependency_roots: { framework: ["Rails"], external: ["Rails"] } } },
      { path_thresholds: { true => {} } }, { path_thresholds: { "*.rb" => { file: 0.0 / 0.0 } } },
      { baseline: { exceptions: {} } }, { baseline: { exceptions: [{ policy: "warn" }] } },
      { baseline: { exceptions: [{ policy: "unexpected", reason: "reason", unit: "id" }] } }
    ]
    errors.each { |input| assert_raises(CDD::Error) { CDD::Configuration.new(input) } }
  end

  def test_cli_error_status_and_sarif_diagnostics
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        assert_equal 0, cli("--help").first
        assert_equal 0, cli("version").first
        assert_equal 0, cli("rules", "list").first
        assert_equal 2, cli("rules", "explain", "missing").first
        assert_equal 0, cli("config", "validate").first
        assert_equal 2, cli("config", "other").first
        assert_equal 2, cli("unknown").first
        assert_equal 2, cli("analyze", "--format", "invalid").first
        assert_equal 2, cli("analyze", "--config", "missing.yml").first
        assert_equal 2, cli("baseline", "check").first
        assert_equal 2, cli("baseline", "unknown").first
        assert_equal 2, cli("analyze", "missing.rb").first
        File.write(".cdd.yml", "version: 2")
        assert_equal 2, cli("config", "validate").first
        File.delete(".cdd.yml")
        File.write("invalid.rb", "class Invalid")
        status, output = cli("analyze", "--format", "sarif")
        assert_equal 2, status
        invocation = JSON.parse(output).dig("runs", 0, "invocations", 0)
        refute invocation.fetch("executionSuccessful")
        assert_equal "error", invocation.fetch("toolExecutionNotifications").first.fetch("level")
      end
    end
  end

  def test_git_staged_rename_and_base_parse_error
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        CDD::Git.git(root, "init", "-q")
        Dir.mkdir("app")
        File.write("app/old.rb", "class Order; end")
        File.write("app/invalid.rb", "class Invalid")
        CDD::Git.git(root, "add", ".")
        CDD::Git.git(root, "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "Initial fixture")
        CDD::Git.git(root, "mv", "app/old.rb", "app/new.rb")
        CDD::Git.git(root, "rm", "app/invalid.rb")
        Dir.chdir("app") do
          status, output = cli("analyze", "--staged", "--format", "json")
          assert_equal 2, status
          result = JSON.parse(output)
          assert_equal "invalid.rb", result.fetch("diagnostics").first.fetch("file")
          rename = result.dig("git", "changes").find { |item| item.fetch("status").start_with?("R") }
          assert_equal ["old.rb", "new.rb"], rename.fetch("paths")
          assert_equal "new.rb", result.fetch("units").first.fetch("file")
        end
      end
    end
  end

  def test_nested_flow_preserves_each_contribution
    result = CDD::Analyzer.new.analyze_source(<<~RUBY)
      class Example
        def execute(items)
          for item in items
            until accepted || (valid && usable)
              case item
              when 1 then try_again
              when 2 then give_up
              else try_again
              end
            end
          end
          action rescue fallback
        end
      end
    RUBY
    method = result.units.find { |unit| unit.scope == "method" }
    assert_equal({ "case_branch" => 2, "condition_clause" => 3, "conditional" => 1,
      "exception_handling" => 2, "iteration" => 2 }, method.contributions)
    assert_equal 10, method.score
  end

  def test_qualified_class_declaration_resolves_after_later_namespace
    result = CDD::Analyzer.new.analyze_source(<<~RUBY)
      class Parent::Child < ::Root
        def process = Item.call
      end
      class Root
        class Item; end
      end
      module Parent; end
    RUBY
    method = result.units.find { |unit| unit.name == "Parent::Child#process" }
    assert_equal ["Root::Item"], method.dependencies
  end

  def test_rails_inflection_and_explicit_unresolved_overrides
    result = CDD::Analyzer.new(configuration: CDD::Configuration.new(profile: "rails")).analyze_source(<<~RUBY)
      class Person; end
      class Box; end
      class Assembly < ApplicationRecord
        has_many :people
        has_many :boxes
        has_many :suppliers, class_name: runtime_model
      end
    RUBY
    unit = result.units.find { |candidate| candidate.name == "Assembly" }
    assert_equal %w[Box Person], unit.dependencies
    assert_includes unit.to_h[:unresolved_dependencies], "(dynamic association)"
    assert_equal 3, unit.contributions["rails_association"]
  end

  def test_source_file_and_directory_entry_points_produce_equivalent_units
    Dir.mktmpdir do |root|
      path = File.join(root, "order.rb")
      File.write(path, "class Order; def run = Payment.call; end")
      File.write(File.join(root, "payment.rb"), "class Payment; end")
      analyzer = CDD::Analyzer.new
      by_file = analyzer.analyze_file(path)
      assert_equal by_file.units, analyzer.analyze_file("order.rb", root: root).units
      by_collection = analyzer.analyze_files(["order.rb"], root: root)
      by_directory = analyzer.analyze_directory(root)
      assert_equal by_file.units, by_collection.units
      assert_equal by_file.units, by_directory.units.select { |unit| unit.file == "order.rb" }
      assert_equal ["Payment"], by_file.units.first.dependencies
      assert_raises(CDD::Error) { analyzer.analyze_directory(File.join(root, "absent")) }
      File.symlink("missing.rb", File.join(root, "broken.rb"))
      assert_raises(CDD::Error) { analyzer.analyze_directory(root) }
    end
  end

  private

  def cli(*args)
    out = StringIO.new
    err = StringIO.new
    [CDD::CLI.run(args, out: out, err: err), out.string, err.string]
  end
end

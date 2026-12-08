require "minitest/autorun"
require "tmpdir"
require "stringio"
require "cdd/cli"
require "cdd/language_server"

class RoadmapTest < Minitest::Test
  def test_signatures_enrich_evidence_without_counting_as_ruby
    Dir.mktmpdir do |root|
      File.write(File.join(root, "handler.rb"), "module Shop; class Handler; def run = HandlerType.call; end; end")
      File.write(File.join(root, "types.rbs"), "module Shop\n  class HandlerType\n  end\nend\n")
      config = CDD::Configuration.new(project: { signatures: ["**/*.rbs"] })
      analyzer = CDD::Analyzer.new(configuration: config, workers: 2, cache: File.join(root, "cache"))
      result = analyzer.analyze_directory(root)
      assert result.complete?, result.diagnostics.inspect
      reference = result.units.find { |unit| unit.scope == "method" }.references.first
      assert_equal ["Shop::HandlerType", "rbs", "resolved", 0],
        [reference.dependency, reference.dependency_kind, reference.resolution, reference.weight]
      assert_equal 1, result.summary.files
      fingerprint = analyzer.project_fingerprint(root: root)
      assert_equal result.to_h, analyzer.analyze_directory(root).to_h
      File.write(File.join(root, "types.rbs"), "class")
      refute_equal fingerprint, analyzer.project_fingerprint(root: root)
      invalid = analyzer.analyze_directory(root)
      refute invalid.complete?
      assert_equal "types.rbs", invalid.diagnostics.first.fetch(:file)
    end
  end

  def test_parallel_and_cache_match_serial_including_dependency_changes
    Dir.mktmpdir do |root|
      cache = File.join(root, "cache")
      File.write(File.join(root, "service.rb"), "class Service; def run = Delegate.call; end")
      File.write(File.join(root, "delegate.rb"), "class Delegate; end")
      serial = CDD::Analyzer.new
      parallel = CDD::Analyzer.new(cache: cache, workers: 3)
      expected = serial.analyze_directory(root).to_h
      assert_equal expected, parallel.analyze_directory(root).to_h
      entry = Dir[File.join(cache, "*.json")].fetch(0)
      old = Time.at(0)
      File.utime(old, old, entry)
      assert_equal expected, parallel.analyze_directory(root).to_h
      assert_equal old, File.mtime(entry)
      File.write(entry, "not JSON")
      assert_equal expected, parallel.analyze_directory(root).to_h
      File.write(File.join(root, "delegate.rb"), "class Other; end")
      actual = parallel.analyze_directory(root).to_h
      refute_equal expected, actual
      assert_equal serial.analyze_directory(root).to_h, actual
      assert_raises(CDD::Error) { CDD::Analyzer.new(workers: 0) }
    end
  end

  def test_html_escapes_source_paths_and_includes_diagnostics
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        File.write("<img>.rb", "class Example; execute if ready; end")
        File.write("<script>.rb", "class Broken")
        out = StringIO.new
        status = CDD::CLI.run(%w[explain --threshold 1 --format html], out: out, err: StringIO.new)
        assert_equal 2, status
        assert_includes out.string, "&lt;img&gt;.rb"
        assert_includes out.string, "&lt;script&gt;.rb"
        assert_includes out.string, "conditional: 1"
        refute_includes out.string, "<script>"
      end
    end
  end

  def test_language_server_uses_unsaved_project_inputs_and_utf16
    Dir.mktmpdir do |root|
      File.write(File.join(root, ".cdd.yml"), "thresholds:\n  class: 1\n")
      root_uri = "file://#{root}"
      uri = "#{root_uri}/service.rb"
      other = "#{root_uri}/type.rb"
      source = '"😀"; class Service; run if ready; end'
      messages = [
        { id: 1, method: "initialize", params: { rootUri: root_uri } },
        { method: "textDocument/didOpen", params: { textDocument: { uri: other, text: "class Type; end", version: 1 } } },
        { method: "textDocument/didOpen", params: { textDocument: { uri: uri, text: source, version: 1 } } },
        { method: "textDocument/didChange", params: { textDocument: { uri: uri, version: 2 },
          contentChanges: [{ text: "class Service; Type.call; Type.call; end" }] } },
        { method: "textDocument/didChange", params: { textDocument: { uri: uri, version: 3 },
          contentChanges: [{ text: "class Broken" }] } },
        { method: "textDocument/didClose", params: { textDocument: { uri: uri } } },
        { id: 2, method: "shutdown" }, { method: "exit" }
      ]
      output, status = lsp(messages)
      assert_equal 0, status
      assert_equal "utf-16", output.first.dig("result", "capabilities", "positionEncoding")
      payloads = output.filter_map { |event| event["params"] if event.dig("params", "uri") == uri }
      issue = payloads[0].fetch("diagnostics").fetch(0)
      assert_equal 12, issue.dig("range", "start", "character")
      assert_includes payloads[1].fetch("diagnostics").first.fetch("message"), "2 ICPs"
      assert_equal "parse", payloads[2].fetch("diagnostics").first.fetch("code")
      assert_empty payloads.last.fetch("diagnostics")
    end
  end

  def test_language_server_rejects_remote_roots_and_unknown_requests
    output, status = lsp([
      { id: 1, method: "initialize", params: { rootUri: "file://server/path" } },
      { id: 2, method: "unsupported" }, { method: "exit" }
    ])
    assert_equal 1, status
    assert_equal [-32602, -32601], output.map { |event| event.dig("error", "code") }
  end

  def test_bad_language_server_messages_have_rpc_errors_and_keep_the_session_open
    payload = "{"
    input = StringIO.new("Content-Length: 1\r\n\r\n#{payload}" +
      "Content-Length: 2\r\n\r\n[]" +
      "Content-Length: 29\r\n\r\n" + '{"method":"exit","params":{}}')
    output = StringIO.new
    assert_equal 1, CDD::LanguageServer.new(input, output).run
    assert_includes output.string, '"code":-32700'
    assert_includes output.string, '"code":-32600'
  end

  def test_incomplete_runs_do_not_write_cache_entries
    Dir.mktmpdir do |root|
      cache = File.join(root, "cache")
      analyzer = CDD::Analyzer.new(cache: cache)
      File.write(File.join(root, "broken.rb"), "class Broken")
      refute analyzer.analyze_directory(root).complete?
      assert_empty Dir[File.join(cache, "*.json")]
      File.write(File.join(root, "broken.rb"), "class Fixed; end")
      File.write(cache, "path occupied")
      assert analyzer.analyze_directory(root).complete?
    end
  end

  private

  def lsp(messages)
    framed = messages.map do |message|
      payload = JSON.generate(message)
      "Content-Length: #{payload.bytesize}\r\n\r\n#{payload}"
    end.join
    output = StringIO.new
    status = CDD::LanguageServer.new(StringIO.new(framed), output).run
    payloads = output.string.split(/Content-Length: \d+\r\n\r\n/).reject(&:empty?).map { |message| JSON.parse(message) }
    [payloads, status]
  end
end

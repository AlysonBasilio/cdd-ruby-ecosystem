require "uri"
require_relative "../cdd"

module CDD
  class LanguageServer
    MAX_MESSAGE_BYTES = 16 * 1024 * 1024

    def initialize(input, output)
      @input = input
      @output = output
      @documents = {}
      @shutdown = false
    end

    def run
      @input.binmode
      @output.binmode
      while (payload = read_payload)
        request = parse(payload)
        next unless request
        return @shutdown ? 0 : 1 if request["method"] == "exit"

        dispatch(request)
      end
      @shutdown ? 0 : 1
    rescue IOError, SystemCallError
      1
    end

    private

    def read_payload
      length = nil
      while (line = @input.gets("\n", 4096))
        break if line == "\r\n"
        match = /\AContent-Length: ([0-9]+)\r\n\z/i.match(line)
        length = match[1].to_i if match
      end
      return unless line && length&.between?(1, MAX_MESSAGE_BYTES)

      payload = @input.read(length)
      payload if payload&.bytesize == length
    end

    def parse(payload)
      data = JSON.parse(payload)
      return data if data.is_a?(Hash)

      error(nil, -32600, "Expected a JSON-RPC message object")
      nil
    rescue JSON::ParserError
      error(nil, -32700, "Invalid JSON")
      nil
    end

    def dispatch(request)
      method = request["method"]
      id = request["id"]
      params = request["params"] || {}
      if @shutdown
        error(id, -32600, "The server has shut down") if request.key?("id")
        return
      end

      case method
      when "initialize"
        uri = params["rootUri"] || params.dig("workspaceFolders", 0, "uri")
        @root = File.realpath(uri ? file_path(uri) : (params["rootPath"] || Dir.pwd))
        reply(id, { capabilities: { textDocumentSync: { openClose: true, change: 1, save: true },
          positionEncoding: "utf-16" }, serverInfo: { name: "cdd-lsp", version: VERSION } })
      when "shutdown"
        @shutdown = true
        reply(id, nil)
      when "textDocument/didOpen"
        document = params.fetch("textDocument")
        uri = document.fetch("uri")
        @documents[uri] = { path: file_path(uri), text: document.fetch("text"), version: document["version"] }
        refresh
      when "textDocument/didChange"
        update_document(params)
      when "textDocument/didClose"
        uri = params.fetch("textDocument").fetch("uri")
        @documents.delete(uri)
        publish(uri, [])
        refresh
      when "textDocument/didSave", "workspace/didChangeWatchedFiles", "workspace/didChangeConfiguration"
        refresh
      else
        error(id, -32601, "Unknown method") if request.key?("id")
      end
    rescue Error, ArgumentError, KeyError, TypeError, SystemCallError => e
      if request.key?("id")
        error(id, -32602, e.message)
      else
        notify("window/logMessage", { type: 1, message: e.message })
      end
    end

    def file_path(uri)
      parsed = URI.parse(uri)
      unless parsed.scheme == "file" && parsed.host.to_s.empty? && parsed.path&.start_with?("/") && !parsed.query && !parsed.fragment
        raise Error, "CDD supports local file URIs"
      end

      path = URI::RFC2396_PARSER.unescape(parsed.path)
      if @root && !File.expand_path(path).start_with?(@root.end_with?(File::SEPARATOR) ? @root : "#{@root}#{File::SEPARATOR}")
        raise Error, "File is outside the CDD workspace"
      end
      path
    rescue URI::InvalidURIError
      raise Error, "Invalid file URI"
    end

    def update_document(params)
      document = params.fetch("textDocument")
      existing = @documents[document.fetch("uri")]
      change = params.fetch("contentChanges").last
      return unless existing && change

      raise Error, "CDD expects full document changes" if change.key?("range")

      existing[:text] = change.fetch("text")
      existing[:version] = document["version"]
      refresh
    end

    def refresh
      return if @documents.empty?
      raise Error, "CDD must be initialized first" unless @root

      config_path = File.join(@root, ".cdd.yml")
      configuration = File.file?(config_path) ? Configuration.load(config_path) : Configuration.new
      analyzer = Analyzer.new(configuration: configuration)
      sources = @documents.values.to_h { |document| document.values_at(:path, :text) }
      result = analyzer.analyze_project(root: @root, paths: [], sources: sources)
      by_file = result.units.select(&:violation?).group_by(&:file)
      parser_errors = result.diagnostics.group_by { |item| item.fetch(:file) }
      @documents.each do |uri, document|
        file = Pathname.new(document.fetch(:path)).relative_path_from(Pathname.new(@root)).to_s
        text = document.fetch(:text)
        issues = by_file.fetch(file, []).map { |unit| violation(unit, text) }
        issues.concat(parser_errors.fetch(file, []).map { |item| parse_error(item, text) })
        publish(uri, issues, document[:version])
      end
      unseen = parser_errors.keys - sources.keys.map { |path| Pathname.new(path).relative_path_from(Pathname.new(@root)).to_s }
      notify("window/logMessage", { type: 2, message: "CDD analysis is incomplete in #{unseen.length} other file(s)" }) unless unseen.empty?
    rescue Error => e
      @documents.each { |uri, document| publish(uri, [], document[:version]) }
      notify("window/logMessage", { type: 1, message: e.message })
    end

    def violation(unit, text)
      { range: { start: position(text, unit.offset), end: position(text, unit.offset + unit.length) },
        severity: 2, source: "cdd", code: "CDD/IntrinsicComplexity",
        message: "#{unit.name} has #{unit.score} ICPs (maximum: #{unit.threshold})." }
    end

    def parse_error(item, text)
      lines = text.lines
      row = [item.fetch(:line, 1) - 1, 0].max
      offset = lines.first(row).sum(&:bytesize) + item.fetch(:column, 1) - 1
      location = position(text, offset)
      { range: { start: location, end: location }, severity: 1, source: "cdd",
        code: "parse", message: item.fetch(:message) }
    end

    def position(text, offset)
      prefix = text.byteslice(0, offset).scrub
      column = prefix.rpartition("\n").last.encode(Encoding::UTF_16LE).bytesize / 2
      { line: prefix.count("\n"), character: column }
    end

    def publish(uri, diagnostics, version = nil)
      values = { uri: uri, diagnostics: diagnostics }
      values[:version] = version unless version.nil?
      notify("textDocument/publishDiagnostics", values)
    end

    def notify(method, params) = send_message({ method: method, params: params })
    def reply(id, result) = send_message({ id: id, result: result })
    def error(id, code, message) = send_message({ id: id, error: { code: code, message: message } })

    def send_message(payload)
      data = JSON.generate({ jsonrpc: "2.0" }.merge(payload))
      @output.write("Content-Length: #{data.bytesize}\r\n\r\n", data)
      @output.flush
    end
  end
end

require "uri"

module CDD
  module SARIF
    RULE_ID = "CDD/IntrinsicComplexity"

    module_function

    def report(result)
      {
        "$schema" => "https://json.schemastore.org/sarif-2.1.0.json", version: "2.1.0",
        runs: [{
          tool: { driver: { name: "cdd-ruby", version: VERSION,
            rules: [{ id: RULE_ID, shortDescription: { text: "Intrinsic complexity threshold" } }] } },
          columnKind: "unicodeCodePoints",
          invocations: [{
            executionSuccessful: result.complete?,
            toolExecutionNotifications: result.diagnostics.map { |diagnostic| notification(diagnostic) }
          }],
          results: result.units.select(&:violation?).map { |unit| violation(unit) }
        }]
      }
    end

    def violation(unit)
      data = {
        ruleId: RULE_ID, level: "warning",
        message: { text: "#{unit.name} has #{unit.score} ICPs (maximum: #{unit.threshold})." }
      }
      data[:locations] = [location(unit.file, unit.line)] if unit.file
      data
    end

    def notification(diagnostic)
      { level: "error", message: { text: diagnostic.fetch(:message) },
        locations: [location(diagnostic.fetch(:file), diagnostic[:line])] }
    end

    def location(file, line)
      path = URI::RFC2396_PARSER.escape(file, /[^a-zA-Z0-9._~\/-]/)
      physical = { artifactLocation: { uri: path } }
      physical[:region] = { startLine: line } if line
      { physicalLocation: physical }
    end
  end
end

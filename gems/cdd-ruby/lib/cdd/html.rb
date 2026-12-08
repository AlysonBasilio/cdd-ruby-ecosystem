require "cgi"

module CDD
  module HTML
    module_function

    def report(result, metadata: nil, explain: false)
      config = result.configuration
      summary = result.summary
      rows = result.units.map { |unit| row(unit, metadata, explain) }.join("\n")
      diagnostics = result.diagnostics.map do |item|
        "<li>#{escape([item[:file], item[:line], item[:message]].compact.join(': '))}</li>"
      end.join("\n")
      <<~HTML
        <!doctype html>
        <html lang="en">
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <title>CDD complexity report</title>
        <style>
          body { font: 1rem/1.5 system-ui, sans-serif; margin: 2rem auto; max-width: 72rem; padding: 0 1rem }
          table { border-collapse: collapse; width: 100% }
          th, td { border-bottom: 1px solid #aaa; padding: .5rem; text-align: left; vertical-align: top }
          .violation { font-weight: bold }
        </style>
        <main>
          <h1>CDD complexity report</h1>
          <p>#{escape(config.profile)} profile v#{config.profile_version}. #{summary.total_icps} ICPs across #{summary.files} files. #{summary.violations} violations.</p>
          <p>Analysis #{result.complete? ? 'complete' : 'incomplete'}.</p>
          #{diagnostics.empty? ? '' : "<h2>Diagnostics</h2><ul>#{diagnostics}</ul>"}
          <table>
            <thead><tr><th>Unit</th><th>Source</th><th>Scope</th><th>ICPs</th><th>Limit</th><th>Status</th></tr></thead>
            <tbody>#{rows}</tbody>
          </table>
        </main>
        </html>
      HTML
    end

    def row(unit, metadata, explain)
      status = unit.violation? ? "Exceeded by #{unit.exceeded_by}" : "Within limit"
      status = "No limit" unless unit.threshold
      change = metadata&.dig(:unit_statuses, unit.id)
      status = "#{status} (#{change})" if change
      name = escape(unit.name)
      if explain && !unit.findings.empty?
        details = unit.contributions.map { |rule, score| "#{escape(rule)}: #{score}" }.join(", ")
        name = "<details><summary>#{name}</summary>#{details}</details>"
      end
      source = [unit.file, unit.line].compact.join(":")
      "<tr><td>#{name}</td><td>#{escape(source)}</td><td>#{escape(unit.scope)}</td>" \
        "<td>#{unit.score}</td><td>#{unit.threshold}</td><td class=\"#{unit.violation? ? 'violation' : 'status'}\">#{escape(status)}</td></tr>"
    end

    def escape(value) = CGI.escapeHTML(value.to_s)
  end
end

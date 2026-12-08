require "cdd"
require "cdd/git"

module ChurnPilot
  module_function

  # Tied values share the average rank of their positions.
  def ranks(values)
    ranked = Array.new(values.size)
    start = 0
    values.each_index.sort_by { |index| values[index] }.chunk { |index| values[index] }.each do |_, group|
      average = start + (group.size + 1).fdiv(2)
      group.each { |index| ranked[index] = average }
      start += group.size
    end
    ranked
  end

  def correlation(x, y)
    x_mean = x.sum.fdiv(x.size)
    y_mean = y.sum.fdiv(y.size)
    covariance = x.zip(y).sum { |a, b| (a - x_mean) * (b - y_mean) }
    scale = Math.sqrt(x.sum { |a| (a - x_mean)**2 } * y.sum { |b| (b - y_mean)**2 })
    scale.positive? ? covariance / scale : nil
  end

  def partial(xy, xz, yz)
    return unless xy && xz && yz

    scale = Math.sqrt([0, (1 - xz**2) * (1 - yz**2)].max)
    (xy - xz * yz) / scale if scale.positive?
  end

  def run(root, from, to)
    from = CDD::Git.revision(root, from)
    to = CDD::Git.revision(root, to)
    commits = CDD::Git.git(root, "rev-list", "--first-parent", "#{from}..#{to}").lines.map(&:strip)
    raise CDD::Error, "Use a nonempty first-parent window" if commits.empty?
    unless CDD::Git.git(root, "rev-parse", "#{commits.last}^1").strip == from
      raise CDD::Error, "The start must be on the end's first-parent history"
    end

    config = CDD::Configuration.new(profile: "ruby", analysis: { scopes: ["file"] })
    inputs = CDD::Git.sources(root, from) { |path| config.selected_path?(path) }
    analysis = CDD::Analyzer.new(configuration: config).analyze_snapshot(inputs)
    raise CDD::Error, "Baseline snapshot could not be fully parsed" unless analysis.complete?

    churn = Hash.new(0)
    commits.each do |commit|
      paths = CDD::Git.git(root, "diff", "--no-ext-diff", "--no-textconv", "--no-renames",
        "--name-only", "-z", "#{commit}^1", commit, "--").split("\0")
      paths.each { |path| churn[path] += 1 }
    end
    icp = ranks(analysis.units.map(&:score))
    loc = ranks(analysis.units.map { |unit| inputs.fetch(unit.file).lines.count { |line| !line.strip.empty? } })
    changes = ranks(analysis.units.map { |unit| churn[unit.file] })
    icp_churn = correlation(icp, changes)
    loc_churn = correlation(loc, changes)
    icp_loc = correlation(icp, loc)
    {
      project: File.basename(root), from: from, to: to, first_parent_commits: commits.size,
      measured_files: analysis.units.size, changed_measured_files: analysis.units.count { |unit| churn[unit.file].positive? },
      profile: config.profile, profile_version: config.profile_version,
      spearman_icp_churn: icp_churn, spearman_loc_churn: loc_churn,
      spearman_icp_loc: icp_loc, partial_rank_icp_churn_given_loc: partial(icp_churn, icp_loc, loc_churn)
    }.transform_values { |value| value.is_a?(Float) ? value.round(4) : value }
  end
end

if $PROGRAM_NAME == __FILE__
  root, from, to = ARGV
  abort "Usage: bundle exec ruby research/churn_pilot.rb REPO FROM TO" unless root && from && to
  begin
    puts JSON.pretty_generate(ChurnPilot.run(root, from, to))
  rescue CDD::Error => e
    abort e.message
  end
end

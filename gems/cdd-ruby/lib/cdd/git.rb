require "open3"

module CDD
  module Git
    module_function

    def changed_paths(root, base)
      commit = git(root, "rev-parse", "--verify", "--end-of-options", "#{base}^{commit}").strip
      raise Error, "Invalid Git commit" unless commit.match?(/\A[0-9a-f]{40,64}\z/)

      tracked = git(root, "diff", "--no-ext-diff", "--no-textconv", "--name-only", "-z", "--no-renames", commit, "--")
      untracked = git(root, "ls-files", "--others", "--exclude-standard", "-z")
      (tracked.split("\0") | untracked.split("\0")).sort
    end

    def git(root, *args)
      stdout, stderr, status = Open3.capture3("git", "-c", "core.fsmonitor=false", *args, chdir: root, binmode: true)
      raise Error, "Git: #{stderr.strip}" unless status.success?
      stdout
    rescue SystemCallError => e
      raise Error, "Git: #{e.message}"
    end
  end
end

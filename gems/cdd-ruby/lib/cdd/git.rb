require "open3"

module CDD
  module Git
    module_function

    def revision(root, base)
      commit = git(root, "rev-parse", "--verify", "--end-of-options", "#{base}^{commit}").strip
      raise Error, "Invalid Git commit" unless commit.match?(/\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/)

      commit
    end

    def changed_paths(root, base, staged: false)
      changes(root, revision(root, base), staged: staged).flat_map { |change| change.fetch(:paths) }.uniq.sort
    end

    def changes(root, commit, staged: false)
      switches = staged ? ["--cached"] : []
      fields = git(root, "diff", "--no-ext-diff", "--no-textconv", "--name-status", "-z", "--find-renames", "--relative",
        *switches, commit, "--").split("\0")
      entries = []
      until fields.empty?
        status = fields.shift
        paths = fields.shift(status.start_with?("R", "C") ? 2 : 1)
        entries << { status: status, paths: paths }
      end
      unless staged
        paths = git(root, "ls-files", "--others", "--exclude-standard", "-z").split("\0")
        entries.concat(paths.map { |path| { status: "A", paths: [path] } })
      end
      entries.sort_by { |entry| entry.fetch(:paths) }
    end

    def sources(root, commit = nil)
      entries = if commit
        prefix = git(root, "rev-parse", "--show-prefix").delete_suffix("\n")
        git(root, "ls-tree", "-r", "-z", commit, "--", ".").split("\0").map do |row|
          fields, path = row.split("\t", 2)
          mode, _, object = fields.split(" ")
          [path.delete_prefix(prefix), mode, object]
        end
      else
        git(root, "ls-files", "--stage", "-z").split("\0").map do |row|
          fields, path = row.split("\t", 2)
          mode, object, stage = fields.split(" ")
          raise Error, "Unmerged Git index entry: #{path}" unless stage == "0"
          [path, mode, object]
        end
      end
      source_entries = entries.select { |path, mode| path.end_with?(".rb", ".rbs") && %w[100644 100755].include?(mode) && yield(path) }
      return {} if source_entries.empty?

      objects = source_entries.map(&:last).uniq
      data = git(root, "cat-file", "--batch", input: objects.join("\n") + "\n")
      cursor = 0
      blobs = objects.to_h do |object|
        ending = data.index("\n", cursor)
        raise Error, "Missing Git object #{object}" unless ending

        hash, type, size = data.byteslice(cursor...ending).split
        unless hash == object && type == "blob" && size&.match?(/\A\d+\z/)
          raise Error, "Expected Git blob #{object}"
        end
        cursor = ending + 1
        source = data.byteslice(cursor, size.to_i)
        cursor += size.to_i + 1
        [object, source]
      end
      source_entries.to_h { |path, _, object| [path, blobs.fetch(object)] }
    end

    def git(root, *args, input: "")
      stdout, stderr, status = Open3.capture3("git", "-c", "core.fsmonitor=false", *args, chdir: root, binmode: true, stdin_data: input)
      raise Error, "Git: #{stderr.strip}" unless status.success?
      stdout
    rescue SystemCallError => e
      raise Error, "Git: #{e.message}"
    end
  end
end

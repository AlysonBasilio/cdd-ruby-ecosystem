require "pathname"

module CDD
  class Analyzer
    attr_reader :configuration

    def initialize(configuration: Configuration.new)
      @configuration = configuration
    end

    def analyze_source(source, path: "(source)")
      analyze_inputs({ path.to_s => source })
    end

    def analyze_file(path, root: File.dirname(File.expand_path(path)))
      analyze_project(root: root, paths: [File.expand_path(path)])
    end

    def analyze_directory(path)
      analyze_project(root: path)
    end

    def analyze_files(paths, root: Dir.pwd)
      analyze_project(root: root, paths: paths)
    end

    def analyze_project(root: Dir.pwd, paths: nil, sources: {})
      root = File.realpath(root)
      available = select_files(root, [root])
      selected = paths ? select_files(root, paths) : available
      input_paths = (available | selected).sort
      overrides = sources.transform_keys { |path| inside_root!(File.expand_path(path, root), root) }
      inputs = (input_paths | overrides.keys).sort.to_h do |path|
        relative = Pathname.new(path).relative_path_from(Pathname.new(root)).to_s
        [relative, overrides.fetch(path) { read_source(path) }]
      end
      selected = (selected | overrides.keys).map do |path|
        Pathname.new(path).relative_path_from(Pathname.new(root)).to_s
      end
      analyze_inputs(inputs, selected: selected)
    rescue SystemCallError => e
      raise Error, e.message
    end

    def project_fingerprint(root: Dir.pwd)
      root = File.realpath(root)
      inputs = select_files(root, [root]).map do |path|
        [path.delete_prefix(root + File::SEPARATOR), Digest::SHA256.file(path).hexdigest]
      end
      Digest::SHA256.hexdigest(JSON.generate([VERSION, configuration.fingerprint, inputs]))
    rescue SystemCallError => e
      raise Error, e.message
    end

    private

    def read_source(path)
      File.binread(path)
    rescue SystemCallError => e
      e
    end

    def select_files(root, paths)
      paths.flat_map do |path|
        absolute = inside_root!(File.expand_path(path, root), root)
        raise Error, "Input does not exist: #{path}" unless File.exist?(absolute)

        if File.directory?(absolute)
          Dir.glob("**/*.rb", base: absolute).filter_map do |entry|
            file = File.join(absolute, entry)
            next unless File.file?(file) || File.symlink?(file)
            relative = Pathname.new(file).relative_path_from(Pathname.new(root)).to_s
            next unless matches?(configuration.include_patterns, relative) && !matches?(configuration.exclude_patterns, relative)
            inside_root!(file, root)
          end
        else
          [absolute]
        end
      end.uniq.sort
    end

    def inside_root!(path, root)
      prefix = root.end_with?(File::SEPARATOR) ? root : root + File::SEPARATOR
      unless path == root || path.start_with?(prefix)
        raise Error, "Input is outside the project root: #{path}"
      end
      if File.exist?(path)
        real = File.realpath(path)
        unless real == root || real.start_with?(prefix)
          raise Error, "Input points outside the project root: #{path}"
        end
      elsif File.symlink?(path)
        raise Error, "Broken input symlink: #{path}"
      end
      path
    end

    def matches?(patterns, path)
      patterns.any? { |pattern| File.fnmatch?(pattern, path, File::FNM_PATHNAME | File::FNM_EXTGLOB) }
    end

    def analyze_inputs(inputs, selected: inputs.keys)
      trees = {}
      diagnostics = []
      inputs.each do |path, source|
        if source.is_a?(SystemCallError)
          diagnostics << { file: path, message: source.message }
          next
        end
        parsed = Prism.parse(source, filepath: path)
        if parsed.success?
          trees[path] = parsed.value
        else
          parsed.errors.each do |error|
            diagnostics << {
              file: path, line: error.location.start_line,
              column: error.location.start_column + 1, message: error.message
            }
          end
        end
      end
      index = Index.new(trees.values)
      units = trees.filter_map do |path, tree|
        Scoring.new(index, configuration, path).analyze(tree) if selected.include?(path)
      end.flatten
      files = units.select { |unit| unit.scope == "file" }
      findings = files.flat_map(&:findings)
      if configuration.scopes.include?("project")
        units << Unit.new(id: '["project"]', name: "(project)", scope: "project", file: nil,
          line: nil, column: nil, offset: nil, length: nil, findings: findings.freeze,
          references: files.flat_map(&:references).freeze, threshold: configuration.thresholds["project"])
      end
      units = units.select { |unit| configuration.scopes.include?(unit.scope) }.freeze
      summary = Summary.new(total_icps: findings.sum(&:weight), violations: units.count(&:violation?),
        files: files.size, units: units.size)
      Result.new(configuration: configuration, units: units, diagnostics: diagnostics.freeze, summary: summary)
    end
  end
end

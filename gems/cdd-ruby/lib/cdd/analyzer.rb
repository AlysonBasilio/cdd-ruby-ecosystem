require "pathname"

module CDD
  class Analyzer
    attr_reader :configuration

    PreparedProject = Data.define(:root, :inputs, :trees, :diagnostics, :index)

    def initialize(configuration: Configuration.new)
      @configuration = configuration
    end

    def analyze_source(source, path: "(source)")
      analyze_inputs({ path.to_s => source })
    end

    def analyze_file(path, root: nil)
      absolute = File.expand_path(path, root || Dir.pwd)
      analyze_project(root: root || File.dirname(absolute), paths: [absolute])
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

    # A prepared project is a read-only snapshot for tools that inspect many files in one run.
    def prepare_project(root: Dir.pwd)
      root = File.realpath(root)
      inputs = select_files(root, [root]).to_h do |path|
        [Pathname.new(path).relative_path_from(Pathname.new(root)).to_s, read_source(path)]
      end
      trees, diagnostics = parse_inputs(inputs)
      PreparedProject.new(root: root, inputs: inputs.freeze, trees: trees.freeze,
        diagnostics: diagnostics.freeze, index: build_index(trees))
    rescue SystemCallError => e
      raise Error, e.message
    end

    def analyze_prepared_file(project, path:, source:)
      absolute = inside_root!(File.expand_path(path, project.root), project.root)
      relative = Pathname.new(absolute).relative_path_from(Pathname.new(project.root)).to_s
      if project.inputs[relative] == source.b
        return score_inputs(project.trees, project.diagnostics, project.index, [relative])
      end

      changed_trees, changed_diagnostics = parse_inputs({ relative => source })
      trees = project.trees.reject { |file, _| file == relative }.merge(changed_trees).sort.to_h
      diagnostics = project.diagnostics.reject { |item| item[:file] == relative } + changed_diagnostics
      score_inputs(trees, diagnostics, build_index(trees), [relative])
    rescue SystemCallError => e
      raise Error, e.message
    end

    # Analyze a repository snapshot supplied entirely as paths and source bytes.
    def analyze_snapshot(sources)
      inputs = sources.sort.to_h.select { |path, _| configuration.selected_path?(path) }
      analyze_inputs(inputs)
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
            next unless configuration.selected_path?(relative)
            inside_root!(file, root)
          end
        elsif File.file?(absolute)
          [absolute]
        else
          raise Error, "Input must be a regular file or directory: #{path}"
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

    def analyze_inputs(inputs, selected: inputs.keys)
      trees, diagnostics = parse_inputs(inputs)
      score_inputs(trees, diagnostics, build_index(trees), selected)
    end

    def parse_inputs(inputs)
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
      [trees, diagnostics]
    end

    def build_index(trees)
      Index.new(trees.values, dependency_roots: configuration.dependency_roots)
    end

    def score_inputs(trees, diagnostics, index, selected)
      units = selected.sort.flat_map do |path|
        tree = trees[path]
        tree ? Scoring.new(index, configuration, path).analyze(tree) : []
      end
      files = units.select { |unit| unit.scope == "file" }
      findings = files.flat_map(&:findings)
      if configuration.scopes.include?("project")
        units << Unit.new(id: '["project"]', name: "(project)", scope: "project", file: nil,
          line: nil, column: nil, offset: nil, length: nil, source_fingerprint: nil, findings: findings.freeze,
          references: files.flat_map(&:references).freeze, threshold: configuration.thresholds["project"])
      end
      units = units.select { |unit| configuration.scopes.include?(unit.scope) }.freeze
      summary = Summary.new(total_icps: findings.sum(&:weight), violations: units.count(&:violation?),
        files: files.size, units: units.size)
      Result.new(configuration: configuration, units: units, diagnostics: diagnostics.freeze, summary: summary,
        metrics: Metrics.summarize(units, files, diagnostics))
    end
  end
end

require "pathname"

module CDD
  class Analyzer
    attr_reader :configuration

    PreparedProject = Data.define(:root, :inputs, :trees, :diagnostics, :index)

    def initialize(configuration: Configuration.new, workers: 1, cache: nil)
      unless workers.is_a?(Integer) && workers.between?(1, 32)
        raise Error, "workers must be an integer between 1 and 32"
      end

      @configuration = configuration
      @workers = workers
      @cache = AnalysisCache.new(cache) if cache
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
      Digest::SHA256.hexdigest(JSON.generate([*runtime_versions(inputs.map(&:first)), configuration.fingerprint, inputs]))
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
          pattern = configuration.signature_patterns.empty? ? "**/*.rb" : "**/*.{rb,rbs}"
          Dir.glob(pattern, base: absolute).filter_map do |entry|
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
      calculate = lambda do
        trees, diagnostics = parse_inputs(inputs)
        [collect_units(trees, build_index(trees), selected), diagnostics]
      end
      if @cache && inputs.values.all?(String)
        payload = [*runtime_versions(inputs.keys),
          configuration.fingerprint, selected.sort,
          inputs.map { |path, source| [path, source.encoding.name, Digest::SHA256.hexdigest(source)] }]
        key = Digest::SHA256.hexdigest(JSON.generate(payload))
        units, diagnostics = @cache.fetch(key, &calculate)
      else
        units, diagnostics = calculate.call
      end
      result_for(units, diagnostics)
    end

    def runtime_versions(paths)
      uses_signatures = paths.any? { |name| name.end_with?(".rbs") }
      require "rbs" if uses_signatures
      [VERSION, RUBY_VERSION, Prism::VERSION, uses_signatures ? RBS::VERSION : nil]
    end

    def parse_inputs(inputs)
      parsed = ordered_map(inputs.to_a) { |path, source| parse_input(path, source) }
      trees = {}
      diagnostics = []
      parsed.each do |path, tree, messages|
        trees[path] = tree if tree
        diagnostics.concat(messages)
      end
      [trees, diagnostics]
    end

    def parse_input(path, source)
      return [path, nil, [{ file: path, message: source.message }]] if source.is_a?(SystemCallError)

      if path.end_with?(".rbs")
        names, messages = Signatures.parse(source, path)
        return [path, names, messages]
      end
      parsed = Prism.parse(source, filepath: path)
      return [path, parsed.value, []] if parsed.success?

      [path, nil, parsed.errors.map do |error|
        { file: path, line: error.location.start_line,
          column: error.location.start_column + 1, message: error.message }
      end]
    end

    def build_index(trees)
      ruby, signatures = trees.values.partition { |tree| tree.is_a?(Prism::ProgramNode) }
      Index.new(ruby, dependency_roots: configuration.dependency_roots,
        signatures: signatures.flatten, concurrent: @workers > 1)
    end

    def score_inputs(trees, diagnostics, index, selected)
      result_for(collect_units(trees, index, selected), diagnostics)
    end

    def collect_units(trees, index, selected)
      ordered_map(selected.sort) do |path|
        tree = trees[path]
        tree.is_a?(Prism::ProgramNode) ? Scoring.new(index, configuration, path).analyze(tree) : []
      end.flatten(1)
    end

    def ordered_map(items, &block)
      return items.map(&block) if @workers == 1 || items.size < 2

      count = [@workers, items.size].min
      threads = items.each_slice((items.size + count - 1) / count).map do |slice|
        Thread.new(slice) do |batch|
          Thread.current.report_on_exception = false
          batch.map(&block)
        end
      end
      threads.map(&:value).flatten(1)
    ensure
      threads&.each { |thread| thread.join rescue nil }
    end

    def result_for(units, diagnostics)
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

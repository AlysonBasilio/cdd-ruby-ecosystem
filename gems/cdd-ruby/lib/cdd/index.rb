module CDD
  class Index
    # A qualified declaration adds one lexical frame, even when its path has several segments.
    Context = Data.define(:name, :nesting)
    Target = Data.define(:name, :kind) do
      def internal? = %w[class module].include?(kind)
    end

    ROOT = Context.new("", [].freeze)
    BUILTINS = %w[Array BasicObject Binding Class Complex Dir Encoding Enumerable Enumerator Exception FalseClass Fiber File Float Hash IO Integer Kernel Math Method Module Mutex NilClass Numeric Object Proc Process Range Rational Regexp StandardError String Struct Symbol Thread Time TrueClass].freeze
    STDLIB = %w[Benchmark CSV Date DateTime Digest FileUtils JSON Monitor Open3 OpenSSL OptionParser Pathname Psych Set StringIO Tempfile URI YAML Zlib].freeze
    FRAMEWORKS = %w[ActionCable ActionController ActionDispatch ActionMailer ActionText ActionView ActiveJob ActiveModel ActiveRecord ActiveStorage ActiveSupport Rails].freeze

    def initialize(trees, dependency_roots: {}, signatures: [], concurrent: false)
      @names = {}
      @assignments = Hash.new { |hash, key| hash[key] = [] }
      @ancestor_references = Hash.new { |hash, key| hash[key] = [] }
      @ancestors = {}
      @external_kinds = {}
      { "core" => BUILTINS, "stdlib" => STDLIB, "framework" => FRAMEWORKS }.merge(dependency_roots) do |_, builtins, explicit|
        explicit + builtins
      end.each do |kind, names|
        names.each { |name| @external_kinds[name] = kind }
      end

      deferred = []
      trees.each { |tree| scan(tree, ROOT, deferred) }
      until deferred.empty?
        waiting = []
        deferred.each { |node, context| scan(node, context, waiting) }
        break if waiting == deferred

        deferred = waiting
      end

      # Resolve declarations before following ancestor links. In a reopened class, trying
      # to discover its mixins through its own ancestor graph can create recursive searches.
      @ancestors = @ancestor_references.transform_values do |entries|
        entries.reverse.filter_map do |raw, context|
          target = resolve_path(raw, context, [])
          target.name if target&.internal?
        end.uniq.freeze
      end.freeze
      @lookup_cache = {}
      @signature_names = signatures.to_h { |name| [name, true] }
      @lookup_lock = Mutex.new if concurrent
    end

    def declaration(node, context)
      raw = constant(node.constant_path)
      name = if raw&.start_with?("::")
        raw.delete_prefix("::")
      elsif raw&.include?("::")
        prefix, _, leaf = raw.rpartition("::")
        [resolve(prefix, context) || join(context.name, prefix), leaf].join("::")
      else
        join(context.name, raw || "(dynamic namespace)")
      end
      Context.new(name, [name, *context.nesting])
    end

    def constant(node)
      case node
      when Prism::ConstantReadNode then node.name.to_s
      when Prism::ConstantPathNode
        parent = constant(node.parent)
        return if node.parent && !parent
        [parent, node.name].join("::")
      end
    end

    def resolve(raw, context)
      target = lookup(raw, context)
      target.name if target.internal?
    end

    def lookup(raw, context)
      return uncached_lookup(raw, context) unless @lookup_cache

      key = [raw, context]
      if @lookup_lock
        @lookup_lock.synchronize { @lookup_cache[key] ||= uncached_lookup(raw, context) }
      else
        @lookup_cache[key] ||= uncached_lookup(raw, context)
      end
    end

    private

    def uncached_lookup(raw, context)
      target = resolve_path(raw, context, [])
      return target if target

      root = raw.delete_prefix("::")
      namespaces = raw.start_with?("::") ? [""] : [*context.nesting, ""]
      signature = namespaces.lazy.map { |namespace| join(namespace, root) }.find { |name| @signature_names&.key?(name) }
      return Target.new(signature, "rbs") if signature

      name = root
      until name.empty?
        kind = @external_kinds[name]
        return Target.new(root, kind) if kind

        name = name.rpartition("::").first
      end
      Target.new(root, "unresolved")
    end

    def resolve_path(raw, context, trail)
      absolute = raw.start_with?("::")
      head, *tail = raw.delete_prefix("::").split("::")
      return unless head

      namespaces = absolute ? [""] : context.nesting
      entry = namespaces.lazy.filter_map { |namespace| entry_at(join(namespace, head), trail) }.first
      unless entry || absolute
        entry = ancestor_entry(context.name, head, trail)
        entry ||= entry_at(head, trail)
      end
      return entry if tail.empty? || !entry || !entry.internal?

      tail.each do |segment|
        name = join(entry.name, segment)
        entry = entry_at(name, trail) || ancestor_entry(entry.name, segment, trail)
        return Target.new(name, "unresolved") unless entry
        return entry unless entry.internal?
      end
      entry
    end

    def entry_at(name, trail)
      return if trail.include?(name)
      kind = @names[name]
      assignments = @assignments.fetch(name, [])
      return Target.new(name, kind) if kind && assignments.empty?
      return if assignments.empty?

      targets = assignments.map do |raw, context|
        resolve_path(raw, context, trail + [name]) if raw
      end.uniq
      return targets.first if !kind && targets.one? && targets.first&.internal?

      classification = kind || assignments.size > 1 ? "ambiguous" : "unresolved"
      Target.new(name, classification)
    end

    def ancestor_entry(owner, head, trail)
      seen = { owner => true }
      pending = @ancestors.fetch(owner, []).reverse
      until pending.empty?
        parent = pending.pop
        next if seen[parent]

        seen[parent] = true
        found = entry_at(join(parent, head), trail)
        return found if found
        pending.concat(@ancestors.fetch(parent, []).reverse)
      end
      nil
    end

    def scan(node, context, deferred)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        scan_declaration(node, context, deferred)
      when Prism::ConstantWriteNode
        @assignments[join(context.name, node.name.to_s)] << [constant(node.value), context]
        node.compact_child_nodes.each { |child| scan(child, context, deferred) }
      when Prism::CallNode
        if %i[include prepend].include?(node.name) && !node.receiver && !context.name.empty?
          node.arguments&.arguments&.reverse_each do |argument|
            raw = constant(argument)
            @ancestor_references[context.name] << [raw, context] if raw
          end
        end
        node.compact_child_nodes.each { |child| scan(child, context, deferred) }
      when Prism::DefNode, Prism::SingletonClassNode
        # Runtime definitions and singleton ancestors cannot establish lexical ownership.
      else
        node.compact_child_nodes.each { |child| scan(child, context, deferred) }
      end
    end

    def scan_declaration(node, context, deferred)
      raw = constant(node.constant_path)
      if raw && !raw.start_with?("::") && raw.include?("::") && !resolve(raw.rpartition("::").first, context)
        deferred << [node, context]
        return
      end

      inner = declaration(node, context)
      return if inner.name.include?("(dynamic namespace)")

      kind = node.is_a?(Prism::ClassNode) ? "class" : "module"
      @names[inner.name] = @names.fetch(inner.name, kind) == kind ? kind : "ambiguous"
      if kind == "class" && (superclass = constant(node.superclass))
        @ancestor_references[inner.name].unshift([superclass, context])
      end
      scan(node.body, inner, deferred) if node.body
    end

    def join(namespace, name)
      namespace.empty? ? name : "#{namespace}::#{name}"
    end
  end
end

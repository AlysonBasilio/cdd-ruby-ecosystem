module CDD
  class Index
    # Lexical nesting and the declared path differ for `class A::B`.
    Context = Data.define(:name, :nesting)

    ROOT = Context.new("", [].freeze)
    BUILTINS = %w[Array BasicObject Binding Class Complex Dir Encoding Enumerable Enumerator Error Exception FalseClass Fiber File Float Hash IO Integer Kernel Math Method Module Mutex NilClass Numeric Object Proc Process Range Rational Regexp StandardError String Struct Symbol Thread Time TrueClass].freeze

    def initialize(trees)
      @names = {}
      deferred = []
      trees.each { |tree| scan(tree, ROOT, deferred) }
      until deferred.empty?
        waiting = []
        deferred.each { |node, context| scan(node, context, waiting) }
        break if waiting == deferred

        deferred = waiting
      end
    end

    def declaration(node, context)
      path = node.constant_path
      raw = constant(path)
      name = if raw&.start_with?("::")
        raw.delete_prefix("::")
      elsif raw&.include?("::")
        prefix, leaf = raw.rpartition("::").values_at(0, 2)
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
      return unless raw
      return raw.delete_prefix("::") if raw.start_with?("::") && @names.key?(raw.delete_prefix("::"))
      return if raw.start_with?("::")

      [*context.nesting, ""].each do |namespace|
        name = join(namespace, raw)
        return name if @names.key?(name)
        # A known leading constant shadows more distant lexical candidates.
        return if @names.key?(join(namespace, raw.split("::").first))
      end
      nil
    end

    def builtin?(raw)
      BUILTINS.include?(raw.delete_prefix("::").split("::").first)
    end

    private

    def scan(node, context, deferred)
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        raw = constant(node.constant_path)
        if raw && !raw.start_with?("::") && raw.include?("::") && !resolve(raw.rpartition("::").first, context)
          deferred << [node, context]
          return
        end
        context = declaration(node, context)
        @names[context.name] = true unless context.name.include?("(dynamic namespace)")
        scan(node.body, context, deferred) if node.body
      else
        node.compact_child_nodes.each { |child| scan(child, context, deferred) }
      end
    end

    def join(namespace, name)
      namespace.empty? ? name : "#{namespace}::#{name}"
    end
  end
end

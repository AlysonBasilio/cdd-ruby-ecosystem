module CDD
  class Scoring
    EACH = %i[each each_pair each_key each_value each_with_index map select filter reduce inject each_with_object flat_map].freeze
    META = %i[define_method define_singleton_method class_eval module_eval instance_eval class_exec module_exec instance_exec const_set remove_const alias_method].freeze
    COMPOSITION = { include: "module_inclusion", extend: "module_extension", prepend: "module_prepending" }.freeze

    Frame = Struct.new(:name, :scope, :location, :events, keyword_init: true)

    def initialize(index, configuration, file)
      @index = index
      @config = configuration
      @file = file
      @frames = []
      @ids = Hash.new(0)
      @units = []
    end

    def analyze(tree)
      within(@file, "file", tree.location) { walk(tree, Index::ROOT) }
      @units.sort_by { |unit| [unit.offset, unit.scope, unit.id] }
    end

    private

    def walk(node, context, singleton: false)
      return unless node
      case node
      when Prism::ClassNode, Prism::ModuleNode
        namespace(node, context)
      when Prism::DefNode
        receiver = node.receiver
        owner = receiver && !receiver.is_a?(Prism::SelfNode) ? (@index.constant(receiver) || "(dynamic receiver)") : context.name
        delimiter = receiver || singleton ? "." : "#"
        within("#{owner}#{delimiter}#{node.name}", "method", node.name_loc, source_location: node.location) do
          node.compact_child_nodes.each { |child| walk(child, context, singleton: singleton) }
        end
      when Prism::SingletonClassNode
        walk(node.expression, context)
        walk(node.body, context, singleton: true)
      else
        score(node, context)
        children = node.compact_child_nodes
        children = [node.parent].compact.reject { |parent| @index.constant(parent) } if node.is_a?(Prism::ConstantPathNode)
        children.each { |child| walk(child, context, singleton: singleton) }
      end
    end

    def namespace(node, context)
      inner = @index.declaration(node, context)
      class_node = node.is_a?(Prism::ClassNode)
      within(inner.name, class_node ? "class" : "module", node.constant_path.location, source_location: node.location) do
        if class_node && node.superclass
          add("inheritance", node.superclass.location)
          walk(node.superclass, context)
        end
        walk(node.body, inner)
      end
    end

    def score(node, context)
      case node
      when Prism::IfNode, Prism::UnlessNode
        branch(node)
      when Prism::WhileNode, Prism::UntilNode
        add("iteration", node.keyword_loc)
        clauses(node.predicate)
      when Prism::ForNode
        add("iteration", node.for_keyword_loc)
      when Prism::WhenNode then add("case_branch", node.keyword_loc)
      when Prism::InNode then add("pattern_matching", node.in_loc)
      when Prism::MatchPredicateNode, Prism::MatchRequiredNode then add("pattern_matching", node.operator_loc)
      when Prism::ElseNode
        rule = "conditional"
        add(rule, node.else_keyword_loc) unless @exception_else.delete(node.object_id)
      when Prism::BeginNode
        if node.rescue_clause || node.ensure_clause
          add("exception_handling", node.begin_keyword_loc || node.location)
          if node.else_clause
            @exception_else[node.else_clause.object_id] = true
            add("exception_handling", node.else_clause.else_keyword_loc)
          end
        end
      when Prism::RescueNode then add("exception_handling", node.keyword_loc)
      when Prism::EnsureNode then add("exception_handling", node.ensure_keyword_loc)
      when Prism::RescueModifierNode
        add("exception_handling", node.expression.location)
        add("exception_handling", node.keyword_loc)
      when Prism::AndNode, Prism::OrNode then add("boolean_operator", node.operator_loc)
      when Prism::LambdaNode then add("callable", node.operator_loc)
      when Prism::BlockArgumentNode then add("method_reference", node.location)
      when Prism::ConstantReadNode, Prism::ConstantPathNode then coupling(node, context)
      when Prism::CallNode then call(node, context)
      end
    end

    def branch(node)
      keyword = node.is_a?(Prism::IfNode) ? node.if_keyword_loc : node.keyword_loc
      add("conditional", keyword || node.then_keyword_loc || node.location)
      clauses(node.predicate)
      # A ternary's alternative is visited as an ElseNode.
    end

    def clauses(node)
      if node.is_a?(Prism::AndNode) || node.is_a?(Prism::OrNode)
        clauses(node.left)
        clauses(node.right)
      elsif node.is_a?(Prism::ParenthesesNode) && node.body.is_a?(Prism::StatementsNode) && node.body.body.size == 1
        clauses(node.body.body.first)
      else
        add("condition_clause", node.location)
      end
    end

    def call(node, context)
      name = node.name
      location = node.message_loc || node.location
      add("safe_navigation", node.call_operator_loc) if node.safe_navigation?
      add("iteration", location) if name == :loop && !node.receiver && node.block
      add("enumerable_iteration", location) if EACH.include?(name) && node.block
      add("callable", location) if %i[proc lambda].include?(name) && !node.receiver && node.block
      add("dynamic_dispatch", location) if %i[send __send__ public_send].include?(name)
      add("metaprogramming", location) if META.include?(name)
      add(COMPOSITION[name], location) if COMPOSITION.key?(name) && (!node.receiver || node.receiver.is_a?(Prism::SelfNode))
      rule = RailsRules::CALLS[name]
      if rule && @config.weight(rule) && !node.receiver && %w[class module].include?(@frames.last.scope)
        add(rule, location)
        rails_references(node, context, rule)
      end
    end

    def rails_references(node, context, rule)
      if rule == "rails_association" && (association = RailsRules.association(node))
        target, origin = association
        if target == :dynamic
          if @config.report_unresolved
            add("internal_coupling", origin.location, dependency: "(dynamic association)",
              resolution: "unresolved", dependency_kind: "unresolved")
          end
        else
          # Rails model lookup checks the model's namespace before searching outward.
          parts = context.name.split("::")
          nesting = parts.length.downto(1).map { |length| parts.first(length).join("::") }
          reference(target, origin.location, Index::Context.new(context.name, nesting))
        end
      elsif %w[rails_callback rails_validation].include?(rule) && node.name != :validates
        node.arguments&.arguments&.grep(Prism::SymbolNode)&.each do |callback|
          add(rule, callback.location, dependency: "#{context.name}##{callback.unescaped}",
            resolution: "declared", dependency_kind: "rails_hook")
        end
      end
    end

    def coupling(node, context)
      raw = @index.constant(node)
      reference(raw, node.location, context) if raw
    end

    def reference(raw, location, context)
      target = @index.lookup(raw, context)
      return if target.name == context.name
      unknown = %w[unresolved ambiguous].include?(target.kind)
      return if unknown && !@config.report_unresolved

      status = unknown ? target.kind : "resolved"
      add("internal_coupling", location, dependency: target.name, resolution: status, dependency_kind: target.kind)
    end

    def add(rule, location, dependency: nil, resolution: nil, dependency_kind: nil)
      weight = @config.weight(rule)
      return if weight.nil? && !dependency
      category = dependency ? "coupling" : rule.split("_").first
      methodology = if Configuration::ORIGINAL.include?(rule)
        "adapted"
      elsif Configuration::RAILS.include?(rule)
        "rails"
      else
        "ruby"
      end
      label = rule.tr("_", " ")
      message = dependency ? "#{resolution.capitalize} #{dependency_kind} reference #{dependency}" : label.capitalize
      finding = Finding.new(rule: rule, name: label, category: category,
        weight: dependency && !%w[class module].include?(dependency_kind) ? 0 : (weight || 0),
        file: @file, line: location.start_line, column: location.start_column + 1,
        end_line: location.end_line, end_column: location.end_column + 1,
        start_offset: location.start_offset, length: location.length,
        unit: @frames.last.name, methodology: methodology, message: message,
        dependency: dependency, resolution: resolution, dependency_kind: dependency_kind)
      @frames.reverse_each do |frame|
        frame.events << finding
        next unless %w[class module].include?(frame.scope)

        @frames.first.events << finding
        break
      end
    end

    def within(name, scope, location, source_location: location)
      @exception_else ||= {}
      frame = Frame.new(name: name, scope: scope, location: location, events: [])
      @frames << frame
      yield
      @frames.pop
      references = frame.events.select(&:dependency)
      findings = frame.events.reject { |event| event.dependency && !event.internal_dependency? }
      if @config.strategy != "occurrences"
        findings = findings.uniq { |event| event.dependency || event.object_id }
      end
      key = [@file, scope, name]
      @ids[key] += 1
      @units << Unit.new(id: JSON.generate([*key, @ids[key]]), name: name, scope: scope, file: @file,
        line: location.start_line, column: location.start_column + 1, offset: location.start_offset,
        length: location.length, source_fingerprint: Digest::SHA256.hexdigest(source_location.slice),
        findings: findings.freeze, references: references.freeze,
        threshold: @config.threshold(scope, @file))
    end
  end
end

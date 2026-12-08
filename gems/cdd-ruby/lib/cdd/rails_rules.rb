module CDD
  module RailsRules
    CALLS = {
      "rails_association" => %i[belongs_to has_many has_one has_and_belongs_to_many],
      "rails_validation" => %i[validates validate validates_with],
      "rails_scope" => %i[scope],
      "rails_callback" => %i[before_action after_action around_action before_save after_save around_save
        after_commit after_rollback before_validation after_validation before_create after_create around_create
        before_update after_update around_update before_destroy after_destroy around_destroy],
      "rails_delegation" => %i[delegate delegate_missing_to],
      "rails_nested_attributes" => %i[accepts_nested_attributes_for],
      "rails_concern_hook" => %i[included prepended class_methods]
    }.each_with_object({}) do |(rule, names), entries|
      names.each { |name| entries[name] = rule }
    end.freeze

    INFLECTIONS = { "people" => "person", "children" => "child", "men" => "man",
      "women" => "woman", "indices" => "index", "statuses" => "status" }.freeze

    module_function

    def options(node)
      arguments = node.arguments&.arguments || []
      hash = arguments.last
      return {} unless hash.is_a?(Prism::KeywordHashNode) || hash.is_a?(Prism::HashNode)

      hash.elements.grep(Prism::AssocNode).filter_map do |entry|
        [literal(entry.key), entry.value] if literal(entry.key)
      end.to_h
    end

    def literal(node)
      node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
    end

    def association(node)
      arguments = node.arguments&.arguments || []
      keywords = options(node)
      polymorphic = keywords["polymorphic"]
      return [:dynamic, arguments.first || node] if polymorphic && !polymorphic.is_a?(Prism::FalseNode)

      target = keywords["class_name"]
      if target
        name = literal(target)
        return [name, target] if name&.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        return [:dynamic, target]
      end
      return if keywords.key?("through") || keywords.key?("source")

      name = literal(arguments.first)
      return unless name&.match?(/\A[a-z][a-z0-9]*(?:_[a-z0-9]+)*\z/)

      words = name.split("_")
      if %i[has_many has_and_belongs_to_many].include?(node.name)
        word = words.last
        words[-1] = INFLECTIONS.fetch(word) do
          if word.end_with?("ies")
            word.delete_suffix("ies") + "y"
          elsif word.match?(/(?:ches|shes|xes|sses|zzes)\z/)
            word.delete_suffix("es")
          elsif !word.end_with?("ss", "us")
            word.delete_suffix("s")
          else
            word
          end
        end
      end
      [words.map(&:capitalize).join, arguments.first]
    end
  end
end

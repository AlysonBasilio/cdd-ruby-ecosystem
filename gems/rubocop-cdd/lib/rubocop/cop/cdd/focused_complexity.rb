module RuboCop
  module Cop
    module CDD
      class MethodComplexity < IntrinsicComplexity
        private def target_scope = "method"
      end

      class ClassComplexity < IntrinsicComplexity
        private def target_scope = "class"
      end

      class ModuleComplexity < IntrinsicComplexity
        private def target_scope = "module"
      end

      class FileComplexity < IntrinsicComplexity
        private def target_scope = "file"
      end

      module RuleBudget
        private

        def offense_message(unit)
          return unless %w[class module].include?(unit.scope)

          score = unit.contributions.sum { |rule, weight| budgeted_rule?(rule) ? weight : 0 }
          maximum = cop_config.fetch("Maximum")
          unless (maximum.is_a?(Integer) || maximum.is_a?(Float)) && maximum.finite? && maximum >= 0
            raise ::CDD::Error, "Maximum must be a finite non-negative number"
          end
          return unless score > maximum

          "#{unit.name} has #{score} ICPs for #{cop_name.split('/').last} (maximum: #{maximum})."
        end
      end

      class InternalCoupling < IntrinsicComplexity
        include RuleBudget

        private def budgeted_rule?(rule) = rule == "internal_coupling"
      end

      class MetaprogrammingComplexity < IntrinsicComplexity
        include RuleBudget

        private def budgeted_rule?(rule) = rule == "metaprogramming"
      end

      class RailsComplexity < IntrinsicComplexity
        include RuleBudget

        private def budgeted_rule?(rule) = ::CDD::Configuration::RAILS.include?(rule)
      end
    end
  end
end

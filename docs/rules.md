# Rules and limitations

Each enabled rule has weight one by default. The methodology column records the origin of the behavior. Each score sums findings after the selected coupling deduplication strategy.

| Rule | Methodology | Counts | Excludes |
| --- | --- | --- | --- |
| conditional | CDD adaptation | if, unless, elsif, else, modifier and ternary branches | A guard return itself |
| condition_clause | CDD adaptation | Boolean leaf clauses in if, unless, while, and until predicates | Boolean expressions elsewhere |
| iteration | CDD adaptation | while, until, for, and unqualified loop with a block | Enumerable calls |
| case_branch | CDD adaptation | Each when arm | The case keyword and multiple values in a when arm |
| exception_handling | CDD adaptation | Protected body, each rescue, exception else, ensure, and both parts of modifier rescue | Plain begin, raise, and retry |
| internal_coupling | CDD adaptation | Resolved class and module constant references, including explicit Rails class_name literals in the Rails profile | Self-references, unresolved references, and recognized built-in names |
| boolean_operator | Ruby | Each short-circuit operator, including operators inside scored predicates | Bitwise operators |
| safe_navigation | Ruby | Each safe navigation call | Ordinary call |
| pattern_matching | Ruby | Each in arm, standalone pattern predicate and required match | when clauses |
| enumerable_iteration | Ruby | Curated Enumerable-style method names called with a block or block argument | Calls without blocks |
| callable | Ruby | Lambda syntax and bare proc/lambda with blocks | Ordinary blocks |
| method_reference | Ruby | Explicit block arguments, such as &:to_s or &callback | Implicit block forwarding |
| inheritance | Ruby | Explicit superclass expression | Implicit Object superclass |
| module_inclusion, module_extension, module_prepending | Ruby | include/extend/prepend calls on implicit or explicit self | Unrelated receivers |
| dynamic_dispatch | Ruby | send, public_send, and __send__ calls | Ordinary calls |
| metaprogramming | Ruby | A curated list including define_method, alias_method, const_set and eval/exec variants on modules or instances | Arbitrary runtime-generated methods |
| rails_association, rails_callback, rails_validation, rails_scope, rails_delegation, rails_nested_attributes, rails_concern_hook | Rails | Curated bare DSL calls inside a class or module declaration | Ordinary method-body calls |

Inheritance and module composition have structural costs independent of any resolved coupling cost. An Enumerable call with an explicit block argument can also contribute a method-reference cost. Ruby-specific rules are opt-in through the Ruby, Rails, or custom profiles. Method-name matching may score user-defined lookalikes. The Rails profile handles literal association targets and common model name inflections. When it finds an indexed class or module at the inferred path, it emits a coupling finding. Polymorphic and dynamic explicit targets remain unresolved. Through associations require an explicit class name because the end target depends on the other relationship. Callback names are recorded as declared hooks and method dispatch remains runtime evidence.

Class and module scores include their methods and exclude nested declarations. File scores include nested declarations. Project totals sum file findings, so unique coupling means unique per file for the project view. Reopened declarations are separate units. Anonymous class blocks contribute to the surrounding unit. Singleton-class blocks preserve lexical names. Dynamic receivers and singleton targets can lead to approximate method identities.

The symbol index uses syntactic class and module declarations, literal constant assignments, explicit superclass links, and simple bare mixins. It classifies conflicting assignments as ambiguous. Lexical nesting takes precedence over ancestor and top-level lookup. Dependencies listed in the core, stdlib, and Rails namespace catalogs, or explicitly configured ownership roots, appear as zero-weight references. Configure external gem namespaces when the source tree cannot establish ownership. Ruby load order, metaprogramming, autoload, dependency injection, custom inflections, and other runtime behavior can differ from these classifications. A parse failure produces diagnostics and an explicitly incomplete result.

Interpret ICP alongside tests, review, and architecture. Avoid moving points across classes simply to clear a threshold. When evaluating a refactoring, inspect the affected dependencies and consider whether the new boundaries make code easier to understand.

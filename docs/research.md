# Methodology research

CDD is a team practice in which developers select constructs and relationships that may hamper understanding, assign each an Intrinsic Complexity Point (ICP) cost, and use a limit to decide when to review or refactor a code unit. The 2022 Handora study reports experiences from one Java team, using commit traces and developer perceptions. It draws inspiration from cognitive load theory and working-memory research. Its design does not establish a causal relationship between a score and comprehension or a transferable capacity limit. [Handora study, sections 2 and 3](https://arxiv.org/abs/2210.07342) · [2020 definition](https://doi.org/10.1109/ICSME46990.2020.00087)

| Handora cost | Ruby interpretation |
| --- | --- |
| One per branch, including else and loops | Count each AST branch or loop once. Treat a ternary as two branches and each when arm as one branch. |
| One per condition in a decision, including a single condition | Count leaf clauses of short-circuit Boolean trees in if/unless/while/until predicates. Follow parentheses. |
| One per try, catch, and finally block | Count protected body, each rescue arm, exception else, and ensure. |
| One per use of selected project types | Count statically resolvable project class/module references. Occurrence counting is the original default. |
| Half a point per declaration involving selected external types | Ruby has no direct equivalent to Java variable type declarations. No automatic external score in the original profile. |

The study reports an initial limit of ten and describes changes and exceptions in practice. These values were team policies. A threshold of fourteen has no measured validity for Ruby, Rails, or AI-generated code. The Ruby and Rails profiles add rules independently of the study. Method, module, file, and project scores are adaptations. Project source indexing provides an approximation when Ruby loading, ancestor lookup, aliases, or generated constants affect resolution.

Cyclomatic complexity approximates decision paths. ABC counts assignments, branches, and conditions. Flog scores language operations, Flay detects structural duplication, Reek detects smells, and RubyCritic aggregates analysis. A CDD tally also exposes configured costs for project relationships and gives each point a source location. [Flog](https://github.com/seattlerb/flog) · [Flay](https://github.com/seattlerb/flay) · [Reek](https://github.com/troessner/reek) · [RubyCritic](https://github.com/whitesmith/rubycritic)

The Apache-2.0 Go-based cdd-lint implementation documents a configurable policy and cross-language AST analysis. Its operating defaults and documentation are secondary sources. The Ruby implementation reads original rule examples from the Handora paper. [cdd-lint](https://github.com/jonasalessi/cdd-lint)

Prism provides Ruby-maintained AST nodes, byte offsets, and parse diagnostics with a small runtime dependency. The parser gem supports historical Ruby grammar and powers part of the RuboCop ecosystem. RuboCop AST is useful for cops, while a Prism-based core keeps the standalone gem independent. RBS and Ruby LSP are candidates for future resolution or editor integration. [Prism](https://github.com/ruby/prism) · [parser](https://github.com/whitequark/parser) · [RuboCop AST](https://github.com/rubocop/rubocop-ast) · [RuboCop plugins](https://docs.rubocop.org/rubocop/plugin_migration_guide.html) · [RBS](https://github.com/ruby/rbs) · [Ruby LSP](https://github.com/Shopify/ruby-lsp)

Open questions include whether teams agree on relevant constructs, whether ICP correlates with comprehension time after controlling for familiarity and size, and when unique coupling predicts review effort better than occurrence counting. Validate with preregistered questions, multiple codebases and developer experience levels, and separate accuracy audits of static resolution.

The GitHub API listed all twelve GitHub repositories above or in the initial references as unarchived in December 2026. It reported MIT for Prism, RuboCop AST, RuboCop, Ruby LSP, Reek and RubyCritic, Apache-2.0 for cdd-lint, and unspecified or inconclusive SPDX metadata for parser, RBS, Flog, Flay and pilares-design-codigo. The rule design uses the paper and independently expressed semantics. No third-party source was copied.

The [DEV methodology article](https://dev.to/asouza/cdd-como-tornar-a-avaliacao-de-complexidade-de-codigo-mensuravel-1gj8) and [Deveficiente technical-debt article](https://deveficiente.com/blog/divida-tecnica-para-quem-3eii) responded successfully during research. [Pilares Design Código](https://github.com/asouza/pilares-design-codigo) is a first-party practitioner reference. The case study remains the source for the scoring examples used in tests.

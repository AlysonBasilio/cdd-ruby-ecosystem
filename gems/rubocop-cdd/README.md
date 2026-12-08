# rubocop-cdd

Add `rubocop-cdd` under `plugins:` in `.rubocop.yml`, then run `rubocop --only CDD/IntrinsicComplexity` from the project root. This extension delegates scoring to the standalone cdd-ruby gem.

## Focused cops

`CDD/MethodComplexity`, `CDD/ClassComplexity`, `CDD/ModuleComplexity`, and `CDD/FileComplexity` apply the core threshold to their named scope. `CDD/InternalCoupling`, `CDD/MetaprogrammingComplexity`, and `CDD/RailsComplexity` apply a separate `Maximum` ICP budget to the relevant contributions at each class or module declaration.

Focused cops are opt-in. When replacing the aggregate rule with focused rules, disable `CDD/IntrinsicComplexity` to avoid overlapping score reports. Rule budgets use the selected CDD profile. Enable the Ruby profile for metaprogramming contributions or the Rails profile for Rails DSL contributions.

```yaml
plugins:
  - rubocop-cdd
CDD/IntrinsicComplexity:
  Enabled: false
CDD/MethodComplexity:
  Enabled: true
  Thresholds:
    Method: 7
CDD/InternalCoupling:
  Enabled: true
  Maximum: 5
```

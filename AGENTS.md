# CDD development

Run both test suites when changing scoring or the adapter. Keep core dependencies independent of RuboCop and Rails. Add a fixture for changed scoring semantics, document the rationale, and version the affected profile when its meaning changes. Inspect findings and dependencies before refactoring. Preserve behavior and design cohesion when addressing a score. Update baselines only as an explicit, reviewable change.

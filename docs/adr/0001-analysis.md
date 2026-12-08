# Prism core and RuboCop adapter

Use Prism in the core and preserve its source byte offsets for editor integrations. Parse each analysis input once, build a project symbol index before scoring, and emit a location and methodology for every contribution. Use one core API from both entry points. Keep RuboCop-specific code in an independently versioned plugin.

Keep scores on lexical class or module declarations, including their methods and excluding nested declarations. Report reopened declarations separately. Deduplicate coupling independently in each requested unit. Compute project totals from file findings rather than overlapping views. Validate with fixtures for the paper's examples, namespace lookup, coupling modes, errors, serialization and RuboCop suppression and score parity.

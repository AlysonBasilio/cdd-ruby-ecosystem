# Historical pilot results

The pilot evaluated two public repositories over 50 first-parent commits each using Ruby scoring profile version 2. Correlations are descriptive. The outcome is the number of later commits touching each file's baseline path.

| Repository | Baseline files | Files touched | ICP and touches | Nonblank lines and touches | ICP and touches, controlling for lines |
| --- | ---: | ---: | ---: | ---: | ---: |
| Solidus | 1,723 | 215 | 0.1802 | 0.2054 | 0.0744 |
| Rails | 3,251 | 63 | 0.0406 | 0.0603 | -0.0193 |

The pilot found little incremental association after controlling for file length. It pools application and test files, uses two windows, and does not control for past change frequency or ownership. Interpret the results as exploratory associations with repository activity. Claiming an effect on comprehension or agent success would require the [separate prospective trials](study-protocol.md).

Run in a checkout with at least 50 first-parent commits available. The exact comparison revisions are shown below.

```sh
bundle exec ruby research/churn_pilot.rb /path/to/solidus b773f5e2cd526371c15c2fe40f0035f18b2b2d26 aeaabfc87f3bea46ef304ae11f910e9e6814f853
bundle exec ruby research/churn_pilot.rb /path/to/rails 3957dcfc4591c9eaab74bf93c04d1271c9242b99 3235827585d87661942c91bc81f64f56d710f0b2
```

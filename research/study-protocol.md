# Evaluating CDD

## Completed historical pilot

`churn_pilot.rb` analyzes the Ruby files present in a start commit, then counts the number of later first-parent commits that touched each original path. It reports Spearman correlations for ICP, nonblank lines, and future touches and a partial rank association between ICP and touches controlling for file length. Ties use average ranks. Moves appear as a removal and addition. New files in the outcome window are outside the baseline population. Neither project files nor hooks execute.

This exploratory design measures a repository activity proxy. A frequently touched file may reflect feature demand, ownership, releases, or generated code. The pilot measures neither maintenance effort nor prediction accuracy on a held-out population. Future retrospective work should preregister windows, separate production from test files, control for previous touches and ownership, and evaluate against a size-and-churn baseline on held-out repositories.

## Human comprehension trial

Recruit consenting Ruby developers across experience levels. Prepare independently reviewed source snippets and behavioral questions from multiple repositories. Store an answer key and expected decisions before collecting data. Stratify by source length and project and sample across ICP ranks within each stratum. Randomize snippet order and blind participants to all complexity scores. Give each participant only one member of a matched snippet pair to reduce recall.

Record correctness, completion time, timeouts, and prior framework experience. The primary outcome is accuracy. Analyze by mixed effects with participant and task random intercepts and prespecified covariates for source length, experience, and framework. Report effect estimates and uncertainty under both the baseline model and the model with ICP. Design sample size after a small consented usability pilot and preregister exclusion rules before the primary trial. Obtain permission for any private or contributor-level data and share de-identified results.

## Agent trial

Select independently graded Ruby tasks with reproducible tests and commits. Run a randomized paired experiment for each task using the same model snapshot, tool access, token budget, and workspace state. The treatment provides the CDD report and its rule explanations. The control receives the same task and repository without the CDD report. Run repeated trials with prespecified seeds and track every attempt.

Compare task success under held-out tests as the primary outcome. Record regressions, elapsed time, tools used, and tokens as secondary outcomes. Preserve logs, the exact prompts and model identifier, task hashes, and scoring instructions. Report paired effects with uncertainty clustered by task. Analyze changes in ICP independently of success to detect metric gaming.

The human and agent trials require participants or an authorized model-run budget and test infrastructure. No trial outcomes have been collected.

# Benchmarks

These runs used Ruby 3.4.8, Prism 1.9.0, and the 0.2.0 source in a Debian Linux environment on an Intel Xeon Platinum 8573C with a two-CPU cgroup quota. Each row is one instrumented run. Resolution time overlaps indexing and scoring. Throughput covers the whole analysis. Peak RSS comes from Linux `VmHWM` and includes the Ruby process.

| Dataset | Profile | Files | Units | Total s | Parse s | Index s | Resolve s | Score s | Files/s | Peak KiB |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Solidus v4.5.0 (`aeaabfc`) | rails | 1,793 | 6,146 | 3.465 | 0.639 | 0.300 | 0.138 | 1.991 | 517.5 | 166,996 |
| Rails v8.0.2 (`3235827`) | rails | 3,251 | 46,168 | 18.913 | 5.193 | 0.502 | 1.711 | 9.694 | 171.9 | 585,632 |
| Ruby 3.4.8 source archive, `lib/` | ruby | 879 | 18,220 | 3.761 | 0.710 | 0.068 | 0.239 | 2.730 | 233.7 | 298,768 |

Reproduce with `bundle exec ruby benchmark/real_project.rb PROJECT_ROOT PROFILE`. The Rails repositories were checked out at the indicated tags. For Ruby itself, use the `lib` directory of the official Ruby 3.4.8 source archive. All three measured runs completed with zero parse diagnostics.

The project analyzer retains ASTs and findings in memory. Git analysis currently builds complete base and current analyses before filtering the report. The RuboCop adapter reuses its prepared index within a cop instance and rebuilds it for a changed buffer. In a separate Solidus run, preparing the snapshot took 1.088 seconds. Scoring one controller from that snapshot took 0.003 seconds, compared with 0.984 seconds to build a fresh index and score that controller. Results matched. Adding a small Ruby file in the working tree and comparing against HEAD took 4.615 seconds and reported one changed unit. Run `bundle exec ruby benchmark/workflow.rb PROJECT_ROOT RELATIVE_RUBY_FILE HEAD` with the same class addition to reproduce. These measurements cover core snapshot reuse and Git impact analysis. They exclude RuboCop process startup and its own persistent cache.

## 0.3.0 workers and persistent cache

On the same Solidus checkout with the original profile, one run of each mode produced identical reports for 1,793 files. The serial run took 2.810 seconds and four workers took 2.011 seconds. Creating the first cache entry took 2.349 seconds and reading it in a subsequent analysis took 0.598 seconds. The JSON entry occupied 20,487,709 bytes. Run `cdd analyze` from the checkout with and without `--workers 4`, then run twice with the same private `--cache DIR`. Use the same configuration for every run and compare JSON output. Treat the timings as samples from one environment.

---
name: r-performance-workflow
description: Optimize R package speed or memory use with semantic checks and comparable benchmarks. Use for performance investigations, benchmark harnesses, and optimization phases.
---

# R Performance Workflow

Use this skill for performance work in R packages where evidence must survive
across agents and sessions.

## First Pass

1. Apply `$r-package-workflow`; if compiled code is involved, also apply
   `$r-rcpp-package`.
2. Use [private project lookup](../planning-workflow/references/plan-file-visibility.md#private-project-lookup)
   for earlier benchmarks and handoffs. Search the underlying operation across
   studies, including legacy ignored files and work after a plan closed.
   Before repeating a rejected experiment, identify what changed in the workload,
   comparison or implementation that could change the decision.

3. Capture current worktree state and do not mix unrelated cleanup with
   performance work.
4. Define the acceptance question before editing: what must stay semantically
   identical, what speed or allocation evidence is expected, and what benchmark
   is strong enough to justify the change. Consult `$local-r-dataset-manifest`
   before choosing or acquiring local or shared benchmark data, selecting
   components or rebuilding neighbor graphs.
5. When a benchmark grid compares providers, adapters, or methods, identify the
   supported combinations and exclusions before choosing cases. Smoke-test each selected
   mapping. When a generator, decoder or cache can change the problem, compare the actual
   inputs with the benchmark specification. Check a property that distinguishes the cases,
   such as input width or, for same-size problems, the gradient at a known point.
   For developer callback benchmarks, preflight required callbacks at resolved
   inputs before counters or timing, validate their contracts, and record excluded
   usability setup. Production validates already-needed results at first consumption
   without replay.

## Phase Discipline

Prefer one scoped optimization per phase. For each phase:

1. Record baseline behavior and benchmark evidence before editing. When reusing saved timings,
   verify that the measured release or commit matches the comparison. For an upgrade claim, use the
   release users are upgrading from.
2. Make the smallest implementation change that targets the bottleneck.
3. Run focused semantic validation before interpreting timings.
4. Benchmark current versus baseline or old wrapper with identical inputs,
   seeds, thread counts, and repetitions.
5. Audit generated-file churn when roxygen, Rcpp attributes, or package metadata
   changed.
6. Update the active plan using the output contract in **Plan And Handoff
   Updates**.
7. At a coherent boundary, continue with the next accepted phase or close when
   the objective is met. Seek review when the next decision exceeds that scope.

Do not claim a performance win from smoke tests, tiny toy data, or noisy single
runs. Use smoke benchmarks to prove the harness works; use evidence benchmarks
to justify source decisions.

Choose how to materialize the baseline before editing. Use same-process old and
new wrappers when both implementations can coexist. Otherwise compare against
a clean worktree or separately installed baseline under the same host and
toolchain. Use separate before/after runs only when neither is practical, and
report environment drift as a limitation of the evidence.

For separately installed compiled variants, use fresh R processes unless safe coexistence or
switching is established. Confirm the intended native implementation with a distinguishing behavior
before accepting semantic or timing comparisons; the reported DLL path alone is insufficient.
If a checkout may contain native objects from another build mode, rebuild from clean source with
release flags. Confirm matching flags for the compared variants in the compiler logs before timing.

When adding a permanent developer benchmark harness under `scripts/` or a
similar repo-local path, document it adjacent to the script. State whether it is
developer evidence rather than package validation, list required and optional
dependencies or datasets, give a tiny smoke command distinct from evidence
benchmark commands, and describe where generated CSV or other benchmark
artifacts may be written and whether they should be committed.

Do not move code into C++ or a lower-level path merely because it looks
optimizable. Require benchmark evidence that the R path is the relevant
bottleneck, and record explicit defer/continue decisions for plausible but
unproven optimizations.

For new optimizer or algorithm method profiles, keep experimental variants as
internal prototypes until benchmark evidence, failure diagnostics, and
complementarity against existing methods justify making them public documented
choices. Do not graduate a method on raw speed alone. To judge what a method adds or
when to recommend it, see
[computational research](../research-depth/references/methods-and-evidence.md#computational-and-algorithm-research).

## Strategic Reassessment

A crossed gate does not authorize indefinite optimization. At each phase boundary, record absolute
whole-operation impact and the remaining gate gap. Pause for user review before another phase when
candidates are marginal, timings cannot close a meaningful gap, or complexity is growing for a
microbenchmark-scale gain. Investigate conflicting profiles and measurements within accepted scope
and budget; escalate consequential tradeoffs or changes to scope or authority. When claiming reuse,
probe a second workload and distinguish artifacts that exist, the public path discovers, and the
consumer can use; prioritize a dominant reachability gap before more same-workload optimization.

Present continue, revise-gate, accept-current, and stop options. If no materiality threshold exists, establish one
instead of assuming every detectable gain is valuable. Scope review packets to correctness, benchmark
fairness, and whether continued optimization is worthwhile.

## Semantic Guardrails

Performance changes must preserve user-visible behavior unless the plan
explicitly accepts a behavior change. Before benchmarking, verify relevant
semantics:

- output shape, type, names, ordering, missing-value handling, and tolerances;
- random seed and thread-count reproducibility contracts;
- sparse, dense, logical, tiny, and invalid-input behavior when relevant;
- public API behavior before private helper details.

Prefer exported API tests. Private-helper tests are acceptable only when they
protect a subtle performance-path invariant that is hard to reach publicly.

## Benchmark Evidence

Create [benchmark scratch](../planning-workflow/references/plan-file-visibility.md#benchmark-scratch)
for temporary libraries, profiles and intermediate results. Pass output paths
explicitly, including `--out "$scratch/results"` for the bundled harness.
Preserve the measurements and replay material after timing, before cleanup.

Capture enough metadata for a future agent to interpret the result:

- package/repo commit or worktree state;
- R version and platform;
- CPU/thread settings and BLAS/OpenMP notes when relevant;
- competing workload and, on laptops, power source/profile;
- seed, data dimensions, data source, repetitions, and warmup choice;
- exact command used to run the benchmark;
- baseline/current labels and result table.

For long timing runs, recheck load and laptop power conditions at existing case or tranche
boundaries. If host activity can trigger a rerun, record the start and end of the timed interval
on a clock you can align with the monitor. Distinguish activity during warmup from overlap with
measured work and flag samples too coarse to tell. When comparability is in doubt, isolate the
affected samples and rerun those cases under comparable conditions. Retain earlier comparable
results.

Keep the launcher and scripts it or its children load unchanged until the benchmark or diagnostic
replay exits. This includes active scratch copies. To prepare a follow-up mid-run, edit a separate
copy or wait for the process to exit.

Use base R `system.time()` when adding benchmark dependencies is undesirable and its elapsed
values resolve the workload. If durations are zero or visibly quantized, use a higher-resolution
timer or equivalent batched work before interpreting speedup ratios.

For specialized comparisons, read the relevant section on
[fits and embeddings](references/benchmark-evidence.md#comparing-fits-and-embeddings),
[scaling and geometry](references/benchmark-evidence.md#scaling-and-geometry),
[optimizer rates and momentum](references/benchmark-evidence.md#optimizer-rates-and-momentum),
[exact replay](references/benchmark-evidence.md#trajectory-identity),
[controls, work budgets, workload selection and run order](references/benchmark-evidence.md#workload-selection-and-run-order), or
[wrapper and builder costs, end-to-end time and CPU accounting](references/benchmark-evidence.md#explaining-end-to-end-time).

Use [benchmark evidence](references/benchmark-evidence.md) for the bundled harness, callback accounting
and selected points, search limits, native CPU profiling or allocation evidence.
Follow the [evidence artifact contracts](references/evidence-artifact-contracts.md) when
[combining R scripts](references/evidence-artifact-contracts.md#reusing-r-scripts), building or
using resumable checkpoints, observing subprocesses, assembling grids, changing shared scoring
or output code, deriving decision artifacts or preparing human-review projections.
If results are noisy, say so and record what stronger workload is needed.

## Plan And Handoff Updates

Keep reusable evidence in the private project even without an execution plan.
When a plan is active, update it after each phase:

- phase goal and implementation summary;
- semantic validation commands and results;
- benchmark command, metadata, and table;
- generated-file audit results when generated artifacts may have changed;
- decision: keep, revert, broaden testing, or continue;
- if tracked experiment code is reverted while benchmark scripts or results are
  kept, state whether retained artifacts still run against current `HEAD`, are
  evidence-only, or depend on reverted local APIs;
- explicit deferrals with the evidence threshold needed to revisit them;
- next recommended phase and guardrails.

Use `$planning-workflow` for handoff format and local plan artifact discipline.
Do not rely on chat history to preserve benchmark interpretation.

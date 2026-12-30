# Benchmark Evidence

Use the bundled harness for a simple case file that should emit raw timing CSV
and plan-ready Markdown. Set `scratch` in the same shell using the
[benchmark scratch convention](../../planning-workflow/references/plan-file-visibility.md#benchmark-scratch).

```sh
test -d "${scratch:?set a private run directory}" &&
  Rscript --vanilla "${HOME}/.agents/skills/r-performance-workflow/scripts/benchmark-evidence.R" \
    path/to/cases.R --reps 5 --seed 1 --out "$scratch/results"
```

The case file must define `benchmark_cases`, a non-empty list of zero-argument functions with
unique, non-empty names. It may also define `benchmark_setup()` and
`benchmark_metadata`, a named list of scalar values. Give each field a unique name. The report
reserves `cases`, `reps`, `seed`, `baseline`, `r_version`, and `platform`.

For each case, the harness starts at `--seed` and increments the seed by one per repetition.
It sets the seed before calling `benchmark_setup()` and the case function. If the case file
generates random inputs when it loads, call `set.seed()` there and record that input seed in
`benchmark_metadata`.

```r
dataset_seed <- 42L
set.seed(dataset_seed)
x <- matrix(rnorm(10000), ncol = 10)

benchmark_metadata <- list(
  dataset = "synthetic",
  dataset_seed = dataset_seed,
  nrow = nrow(x),
  ncol = ncol(x)
)

benchmark_cases <- list(
  baseline = function() old_fn(x),
  current = function() new_fn(x)
)
```

The harness runs cases in list order, completing all repetitions of each case before starting
the next. When host conditions may drift during a comparison, use a harness that alternates
or randomizes case order across repetitions.

The first case is the default baseline. Use `--baseline NAME` to select another
case. The baseline must have a positive, finite median elapsed time under `system.time()`.
For fast operations, batch equivalent work inside each case and check the baseline in a short
run before committing to the full benchmark. The harness checks the median after timing all
cases and exits before writing reports if the baseline fails this check.

The command writes `<prefix>.csv` with per-repetition timings and
`<prefix>.md` with the command, metadata, median/minimum/maximum elapsed time,
and relative speed versus the baseline. To repeat the run, execute the report's `Rscript` command
in a POSIX shell from the original working directory. Benchmark results do not establish
package validity. Before scratch cleanup, keep reusable measurements, the case file and
replay instructions with the [private project record](../../project-knowledge/references/records.md).
Publish benchmark artifacts only when explicitly requested.

## Gate And Probe Design

### Comparing fits and embeddings

For a correctness repair, verify that the timed inputs still exercise the repaired branch after
setup and transformations. A diagnostic or correctness witness outside the measured calls does not
establish that coverage.

Before treating a selector as one factor, resolve conditional defaults. Compare a coherent public profile separately
from fixed-policy variants, and use controlled variants for component-level causal claims.

When comparing elapsed time or peak RSS for ordinary fits, match diagnostic settings across variants.
Collect any needed intermediate snapshots in a separate run so the resource comparison uses fits
without snapshot capture.

When comparing fits by objective value and the methods report their own approximations, score each final output
with the same independently checked evaluator outside the fit timing. Leave the ranking open if that reference
cannot resolve the difference.

When a comparison of two-dimensional embeddings turns on visible layout differences, show paired
plots from the saved coordinates in the first report. Use the same colors for corresponding
groups and comparable axis scales. Include a local measure when neighborhood structure matters.
For neighbor preservation, report the fraction of each point's input neighbors retained in the
map. Name the input reference and both neighborhood sizes. Label agreement answers a different
question and can rank the same maps differently.

If side-by-side maps are hard to compare in an interactive viewer, let the reader switch between
them in the same frame. Keep the view, scale, draw order and highlighting fixed. Check whether
rotation or rescaling between fits explains apparent movement.

When a gap opens or closes, or one map resembles a familiar view of higher-dimensional data,
identify a relationship in the input or a distinction that matters to the task. Check whether
each map preserves it for the same points. For neighborhood recovery, compare the neighbors
each map loses or introduces against a known reference. Unless the task specifies a target
projection, resemblance to a familiar view alone cannot establish which map is better.
If the evidence is unclear, describe the difference without calling it an improvement or a defect.

If the maps suggest mixing in one group or region, compare the neighborhood measure for the
affected points across matched fits. An average over all points can hide the change.

### Scaling and geometry

For a causal size-sensitivity claim, vary size inside a self-similar objective family, evaluate with a size-invariant
witness, and include an analytically scaled-rate trajectory oracle. Use heterogeneous suites to test transfer only
after the within-family mechanism is identified; changing geometry, units, and size together cannot identify size.

Before generalizing a scaling comparison across datasets, screen available inputs for how much the
scaling rule changes axis proportions and overall spread. Choose cases spanning the observed range
or limit the claim to the geometry tested. If both properties change, compare initializations with
matched overall spread to isolate the effect of axis proportions.

For an anisotropic synthetic objective with a known minimizer or meaningful residual partition, pair relative objective
reduction with normalized parameter distance or per-component residual progress. Reconcile disagreements before ranking
methods; stiff directions can dominate the objective gap while other directions remain effectively unchanged.

### Optimizer rates and momentum

For an adaptive method, report configured-rate transfer separately from fixed-budget performance. Measure internal
compensation at matched progress and the iterations required to acquire it. An effective rate that stabilizes only
after proportionally more iterations demonstrates self-calibration, not iteration-count invariance.

When translating a published optimizer schedule, check the effective learning rate under the new
gradient convention in every phase, including both sides of each rate change.

For component ablations whose methods transform gradient magnitude differently, match realized first-step
displacement at a declared reference input and freeze that calibration across the scaling study. Prove claimed
limiting-case identities and run objective-scale and relevant symmetry trajectory oracles before attributing paired
outcomes to the changed component.

When compared variants use different momentum recurrences, control sustained coherent-gradient response as well as the
first step. Normalize the recurrence, compensate the configured rate for its momentum-dependent gain, or report both
responses; otherwise an apparent memory effect may be an implicit update-scale change.

### Trajectory identity

Before replay, specify which numerical fields and callback counts must match exactly. A saved
R fit can include the callback itself. Changing its expression can change the whole-object
checksum even when its values agree on every observed input. If checksums differ, isolate the
differing fields before inferring numerical drift. Check the full serialized object separately
when the claim requires byte identity.

When a strict bridge requires full-trajectory identity, reuse the exact implementation and arithmetic operation order;
algebraically equivalent rewrites can amplify roundoff over long nonlinear trajectories. Pair a short prefix smoke with
a full baseline checkpoint. If only invariant outcomes matter, predeclare tolerant witnesses instead of requiring exact
trajectory reproduction.

### Workload selection and run order

For a recommendation, compare the options the user could choose under matched conditions.
Include a simple alternative that could change the decision, such as a single solver in
place of a staged method. If a proxy guides selection, also score the resulting choice.
For example, a selector can win more pairwise comparisons yet choose settings with higher
loss. Check alternatives discovered from the results on fresh cases before claiming a win.

Before crediting a method for a speedup, check whether the competing method can use the same
optimization. Test the part that transfers and retain the original comparison.
A disabled feature may still prepare data or change arithmetic. Check what runs with it off
before treating that control as equivalent to the original method.

When work per iteration differs, report actual operation counts alongside the nominal budget.
Separate operations with different costs. For an equal-work claim, compare quality at matched
counts and note any schedule changes. Counts alone do not establish elapsed-time savings.

Scope relative gates before observing results, name their workload class, and report absolute medians beside ratios.
Retain crossed unconditional gates as explicit review decisions even when their absolute cost is small.

When run order or timing spread could change a decision to keep an optimization or which workload to
profile, inspect paired timings by implementation and repeat the affected cases with balanced run
order. For multiple timings per process, rotate the baseline along with the candidates or compare
them at matched positions within the process. Verify balance from the recorded execution order.
For example, reversing ABBA leaves A first. Count the blocks that actually ran as ABBA and BAAB.
With three or more variants, compare paired differences by the full order of each recorded
block. Grouping only by which of two variants ran first can hide a reversal in one order.
If the workload ranking still changes, report the competing workloads and their observed gaps.

If an unexplained timing gap survives balanced runs, put the same implementation
in both positions and repeat the affected case. If the gap persists with identical
code, check setup differences such as compilation and warmup before attributing
it to the change. Vary them separately to identify the cause.

When pilot responses select a reduced panel, apply the final feature transform and numerical-invariance rule first.
Derive feasible capacity after structural caps and require every selected unit to retain a downstream feature.

Freeze each case's evaluative or diagnostic role before the grid. Retain raw diagnostic outcomes, but report
role-specific denominators so universally solved or unsolved probes do not silently control an aggregate ranking.

When one initialization or scaling control must serve a frozen heterogeneous input suite, preflight
its numerical suitability on every frozen input before tuning or performance acquisition. Check
finite values, unintended clipping or floor activation, nondegenerate gradients, and applicable
derivative invariants, then freeze one common feasible value. Keep this screen label-free and separate
from optimizer outcomes; it does not permit held-out performance inspection or per-input tuning.

For expensive grids, predeclare the evidence threshold and stop rule, start with distinguishing rows, and summarize
each tranche. Skip rows unlikely to change the decision and record the stop rationale in the plan or handoff.

### Explaining end-to-end time

Use bounded direct/wrapped, zero/one-operation, scaling-heavy, and rich/minimal-result probes to separate costs.
Profiles choose targets; representative whole-operation benchmarks plus the semantic oracle decide what to keep.

When an isolated probe leaves a material gap in public-call timings, measure the boundary in place
or replay it at the same point in the call. For example, generated Rcpp bindings can coerce arguments
before the native body's first timer, at a different cost from a warm standalone conversion.

When a change to an object builder could affect the next operation, time that operation in the
sequence callers use, such as querying an index in the process that built it. Replay the same
saved object in both variants as a separate control for differences in the builder's output.

If one phase allocates less and an unchanged later phase slows down, check whether garbage
collection shifted between phases. In a separate diagnostic run, read `gc.time(TRUE)[3]` before
the first phase and after each phase. Subtract successive readings to estimate elapsed collection
time without forcing collection. Heap growth during setup can affect later timings, so judge the
overall saving from the full call in its usual sequence.

When reconciling component timings with elapsed time, use the same clock or cross-check the clocks
on a known interval. For sums of short intervals, estimate instrumentation overhead from the mean
of repeated empty timing brackets and retain the raw totals alongside any adjusted estimates.

To estimate background work, subtract process CPU time from system CPU time only when the units
and intervals match. If system counters stand still or imply negative background work, discard the
estimate. Try longer blocks of equivalent calls when repeated warm use fits the question.

When variants differ in how often they start short-lived threads and a CPU saving matters to the
decision, cross-check process time with independent accounting over the same work. Several tools
can read the same underlying clock. If using a whole-guest counter, account for other activity
before attributing a difference to the benchmark.

For work split into waves by barriers, measure elapsed time from each wave's start to its last
completion. Compare their sum with the enclosing stage timer to account for time outside those
intervals. Summed worker times measure aggregate activity, and dividing by worker count can
understate elapsed time when occupancy varies.

For storage-backed work, distinguish logical payload from the physical chunks,
shards, pages, or repeated transfers it touches. Compare aligned and scattered
operations with equal logical work to expose amplification; retain a remedy only
when representative whole-operation benchmarks and semantic checks justify it.

## Callback Work Accounting

Define the measured workload boundary and install fresh wrappers for each run. Count attempted physical provider
entries before execution; a composite invocation remains one call while real standalone calls remain visible.

When an R timing wrapper excludes argument preparation, force those arguments before starting its
timer. Lazy evaluation can otherwise charge a nested computation to both timers. Label intentionally
inclusive intervals and do not sum them as disjoint work.

If callback costs differ unexpectedly between methods, compare the values and attributes
the callback receives, including parameter names. If an attribute has no semantic role,
replay the same values with and without it. When using a common convention for timing,
verify that each method's results and evaluation counts still agree with its original run.

When logical numerical work differs from its provider callback, record both axes and the owning phase. Keep native
counters as a separate consistency witness so setup and reporting work cannot be mistaken for algorithm cost.

Callback totals do not identify selected points. Keep tracing outside the timed run, replay
deterministically and require [exact agreement](#trajectory-identity) on results and callback
counts. Identify selected state from parameters, the realized step and any available objective.
Carry state across zero steps, handle improving fallbacks explicitly, and fail closed on
projection mismatch.

When termination can restore, average, project, or replace the final iterate, apply the
[result-identity contract](../../r-package-workflow/references/public-api-contracts.md#result-identity-and-diagnostic-value), audit the return, and name which point owns `solved`.

When a comparison depends on the objective or gradient at the returned point, independently
evaluate it at the returned parameters outside the timed run and its callback budget.
Check each reported diagnostic at the point it describes. If the contract allows a budget
stop to omit a value, label the independent evaluation separately.

If small coordinate changes could explain a discrepancy, compare the returned values with
the coordinates the evaluator actually reads. A separate decimal export and import can move
the point even when the main replay uses binary data. Rescore the original coordinates before
attributing the difference to the solver.

## Search-Budget Exit Diagnosis

Treat a local evaluation cap as a hypothesis, not a diagnosis. Replay beyond it before recommending more budget, then
trace objectives, directional derivatives, parameter displacement, and initial-step choices through the changed exit.

Compare expected objective and parameter changes with their floating-point spacing. Distinguish an uninformative
interpolation initializer from an acceptance condition that no representable step can satisfy.

## Native CPU Profiling

Before substantial native CPU profiling, smoke-test capture through report generation on a known
workload. Confirm the symbol, source-location, and caller detail required by the claim;
command availability and successful sample collection alone do not establish attribution capability.

If attribution fails, distinguish capture limitations from missing reporting support or debug
information. Preserve valid samples and matching binaries or debug information when reporting can be
repaired without new acquisition. When only sampled instruction pointers can be resolved to source,
label that attribution as exclusive; it does not establish callers, inclusive costs, or allocation
behavior.

When matched release benchmarks show a material slowdown after a change to a hot native loop,
consider [disassembling the hot path in both installed binaries](../../numerical-cpp-performance/references/compiler-inspection.md#read-the-release-binary)
to check for changes in vectorization or register spills. Scope timing conclusions to the measured
targets and toolchains.

## Allocation Evidence

For an R heap peak over one stage, reset the counters with `gc(reset = TRUE)` before the stage
and read `max used` with `gc(reset = FALSE)` afterward. Resetting at readout can hide temporary
allocations. Keep this forced-collection probe separate from whole-process peak measurements.

On macOS, if `/usr/bin/time -l` cannot report peak resident memory because a sandbox blocks
its `sysctl` query, a Python wrapper can start a fresh benchmark child and collect its resource
usage with `os.wait4(child.pid, 0)`. Check the returned wait status for benchmark failure and read
`ru_maxrss` from the returned resource-usage object. Label this as whole-child-process peak RSS,
including startup and setup; it does not attribute allocations to an individual operation. This
fallback was exercised on macOS; establish platform units and behavior before using it elsewhere.

When a process exposes a lifetime peak RSS reading, take it immediately before and after the
warmed operation. An increase places the new process peak within that interval. An unchanged
reading gives only an upper bound on peak RSS during the operation.

When ranking implementations by memory footprint on macOS with active memory compression,
compare peak RSS and peak physical footprint over the same measurement interval for each
implementation. Report both by name because they can rank the implementations differently.

To explain a difference in peak RSS between runs, pair RSS samples with stage markers.
Check which buffers were live at each peak and their capacities before attributing the gap
to a particular buffer.

When reporting array bytes retained by a prepared object, include buffers kept alive by
its compiled callable. Count each backing allocation once across the object, the callable
and any views that share storage.

Name the allocation profiler, warmup or JIT policy, and allocation class it can
observe. A zero from warmed `Rprofmem()` means only that the measured run
reported no vector-heap allocation events; it does not prove that R created no
cons cells or performed no allocation work. When a zero is surprising, add a
sanity control that the profiler should detect. If allocation is
decision-critical, select a profiler that observes the relevant class or state
the limitation explicitly.

For R buffer accumulation, measure copying through the actual update helper or callback with
`tracemem()` or `Rprofmem()` at increasing sizes. Preallocation and environment ownership do not by
themselves establish amortized growth: references introduced at that boundary can still cause copies,
even when a similar top-level assignment does not. Direct binding updates in private closure-owned
buffers are one option to test; retain exact output checks and measured allocation scaling as the
acceptance evidence.

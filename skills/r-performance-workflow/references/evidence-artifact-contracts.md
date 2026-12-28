# Evidence Artifact Contracts

Use these contracts when performance evidence must survive incremental runs,
span multiple files, or support a later human decision.

## Observe A Subprocess

When a costly benchmark needs to outlive the interactive session, use an available supervisor
that keeps the workload running after the session exits. Configure the required runtime environment
explicitly. Run a small representative case through that launcher to confirm worker startup and
result writing before starting the full batch.

For a long operational command whose lifecycle is part of the evidence, use the optional Python 3
launcher on Linux or macOS. In the same shell, set `scratch` to a fresh
[run directory](../../planning-workflow/references/plan-file-visibility.md#benchmark-scratch).

```sh
python3 "${HOME}/.agents/skills/r-performance-workflow/scripts/subprocess-evidence.py" \
  --out "${scratch:?set a fresh private run directory}/operation-evidence" \
  --poll-seconds 30 -- Rscript --vanilla -e 'sum(1:10)'
```

The output directory must be new and its parent must exist. It contains separate stdout/stderr logs
and an atomic `report.json` with argv, working directory, UTC start/finish, command-lifecycle elapsed
seconds, and real return code. The helper propagates failure even if the workload wrote an apparent
success artifact. `SIGINT` and `SIGTERM` cancel the owned process group, with at most five seconds
before forced cleanup; independently detached workers are outside that group. Abrupt death of the
observer itself may leave a `running` report, which is incomplete evidence.

Use repeated `--watch FILE` arguments for a bounded before/after file set, interpreted relative to the
invocation directory; missing files are recorded and symlinks or non-regular files are rejected.
Metadata equality establishes only equal size and modification time. Add `--hash` when content
identity matters. A witness failure leaves the child's return code intact in the report but makes
the observer fail. Workload-specific result assertions remain separate.

`--cwd` changes the command's working directory. The observer records argv and leaves program files
in place. The observer does not capture environment variables or measure parent/worker CPU and
memory. Keep R profiling separate and label inclusive samples and component timings by their
measured scope. The existing
[read-only process observer](../../r-package-workflow/references/revdepcheck.md#keep-preparation-outside-the-package-source)
can inspect an already-running Linux process. Run `subprocess-evidence.py --self-test` for temporary
lifecycle, failure, file-witness, and cancellation fixtures.

## Reusing R Scripts

Sourcing a second script can overwrite an input or change what an earlier function finds when
it evaluates a default. Give each independent set of helpers its own
environment with `helpers <- new.env()`, then load its scripts with `source(path, local = helpers)`.
Pass shared inputs and paths explicitly. Check where nested scripts load their dependencies.

After all setup runs, exercise a case that uses the dependency and check the input or result
where it is consumed. File hashes alone cannot tell which binding the call used.

## Resumable Evidence Checkpoints

Treat an incremental checkpoint as an evidence cache rather than a list of
outputs. Give it a versioned schema, bind every reusable result to its exact
semantic design, configuration, and canonical input view, validate structural
invariants before reuse, and save completed increments atomically. Exercise
these guards with bounded mutations that must be rejected.

Scale identity controls to the trust and storage boundary. A self-contained
local checkpoint normally does not need hashes for every nested payload or the
exact harness bytes. Preserve a stable content identity for mutable external
inputs and separately stored artifacts, and use a run identifier when files
must be joined. Treat complete-file hashing and byte-stable no-op reruns as
high-assurance or reproducibility checks when file identity itself matters, not
as universal cache-validity requirements.

Keep acquisition identity separate from reporting schemas and transformations. For a reporting-only
change, retain completed primary evidence and produce a new derived artifact. When a shared producer
hash changes, establish its effect on acquisition semantics before invalidating reuse. Version
changed acquisition separately while preserving earlier evidence and provenance.

For portable persisted artifacts, store relative paths with an explicit owner
root and verify reading them from a different working directory. Machine-local
absolute paths are a separate contract. Check case-fold uniqueness only when
the promised portability requires it.

Capture the producing runtime and toolchain record in the checkpoint and render
later reports from that immutable record. Structurally validate every provenance
field that the report consumes; if provenance must be reconstructed, label it
as reconstruction rather than implying capture during the run.

Treat resumability as a lifecycle state machine. Run the production validator
on the newly initialized zero-result state, each independently persisted valid
prefix, and completion, with required and forbidden fields declared per stage.
Inspect a valid completed state through the minimal read-and-validate dependency
path before loading acquisition-only packages, providers, network clients, or
expensive backends. Exercise that short circuit with later-stage operations
stubbed to fail and at least one genuinely unavailable stage-only dependency.

Define terminal attempts from the numerical result contract rather than from
normal return. Persist success, structured non-success, and thrown conditions
as distinct completed outcomes with their status, messages, diagnostics,
resource use, and timing. Resume should skip every terminal outcome unless an
explicit retry policy says otherwise. Smoke both returned non-success and
thrown paths through save, resume, reporting, and completed replay.

Independent acceptance changes phase authority. A downstream production entry
point must require the accepted upstream state and fail closed on missing or
incomplete evidence; it must not create, repair, or recompute that evidence
unless authority is explicitly reopened. If a later continuation rule depends
on an accepted prior packet, bind that packet as a read-only semantic input,
validate its identity and minimum verdict fields, compute the frozen combination
rule, and render the operand verdicts, combined status, and required action.
Probe representative decision branches and forbidden upstream transitions.

Before cost-bearing provider acquisition or fitting, exercise standalone R
validators with fixtures that preserve provider classes, names, dimnames, and
aggregation shapes. Decide field by field which attributes are semantic and
normalize only incidental ones; follow the metadata-attribute guidance in
[`r-test-hygiene`](../../r-test-hygiene/references/diagnostic-regressions.md#metadata-attributes).

When a checkpoint stores primary per-observation floating evidence and a
redundant aggregate, validate the primary values and calibrate aggregate
consistency to plausible reduction roundoff and the metric's smallest meaningful
resolution. Include the intended row scale or a constructed summation-order
witness when a tiny smoke fixture cannot expose the difference.

## Multi-artifact Output Preflight

Treat every active destination of a multi-artifact evidence command as one
pre-execution contract. Require each explicit path to be a non-missing,
non-empty scalar; define a final-component symlink policy; canonicalize through
existing parents; and reject lexical, relative/absolute, or symlink-parent
aliases before collection or the first write.

Path spelling is not sufficient. Compare platform-appropriate filesystem-object
identity for existing outputs, including hard links, and evaluate prospective
case-fold collisions against the actual destination filesystem rather than the
operating-system name. Any filesystem probe must be private, removed before
collection, and behavior-neutral. Exercise every active-output pairing plus
distinct-file and case-sensitive controls. Rejected configurations must perform
no evidence work and leave files and standard output untouched.

Before an expensive heterogeneous grid, run a tiny representative Cartesian grid covering
every optional schema family through the same bind, partition, summary, serialization,
persisted-input derivation and manifest finalization steps as the full run.

When changing how a benchmark scores or saves results across methods, exercise at least
two methods together before the full timing run, even if all rows share one schema.
Read back the saved rows and check a known difference between methods. Keep these checks
separate from scientific evidence.

## Human Review Projection

Treat a human report as a tested projection of the frozen evaluation contract.
Before a decision gate, crosswalk every required evidence field to the artifact
schema and either a rendered summary or an explicit raw-artifact location. Keep
decision-critical disaggregations visible, and compare rendered counts and
values with their stored source using local deterministic assertions. For
comparable coordinate panels, remove only accepted invariances such as translation
or orientation; preserve common scale or show a scale witness when movement,
collapse, expansion, or outliers matter. Do not let independent auto-scaling
make a nearly unchanged result fill its panel. When extreme points affect the comparison, show
the full extent. A zoomed view can show detail in the central cloud.

Audit every total, peak, and memory label against the exact measured code region
and allocator. Name material exclusions such as result construction,
validation, serialization, accumulated process state, or native allocations
instead of describing a component observation as an end-to-end measurement.

When a derived artifact controls a decision or is reported by byte hash, retain
the executable transformation and make the persisted primary artifact—not a
higher-precision pre-serialization object—its input. Freeze explicit ordering,
precision, and serialization policy, record the producing command, and rerun
the transformation to check byte identity when that identity is part of the
claim. An output hash identifies the file; it does not preserve its provenance.

When a decision depends on strict ordering or exact ties, check that the comparison
survives a round trip through the saved data. Preserve values at round-trip precision
or save the differences computed before formatting. Round only for display.

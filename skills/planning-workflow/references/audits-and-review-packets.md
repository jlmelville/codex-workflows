# Audits And Review Packets

Use this with `$planning-workflow` when converting an audit, model critique, or
external review into executable repository work.

## Audit-To-Plan Conversion

When converting an external audit or model review into a chunk plan:

1. Preserve the source audit. For a linked conversation, check the response for truncation and
   follow links to reports or examples that bear on the findings. The last page of turns can still
   contain a partial answer, and linked files can be absent from the attachment list. Identify
   missing material and limit coverage claims to what you could inspect.
2. Re-check the toolchain before inheriting audit-environment limits. Confirm consequential findings with the
   smallest public probe, focused test, dependency-source inspection, or equivalent executable evidence; use
   static confirmation only when execution is unavailable. A green general suite is baseline evidence, not
   disproof of a claim about an unexercised input.
3. Separate the factual observation, defect classification, and proposed
   remedy. Reproduce the observation, then name the violated contract or
   intended semantics before treating it as a defect. A true observation can
   still receive a no-change disposition when it violates no contract or the
   remedy would create an unjustified compatibility change.
   Before requiring a security boundary, name the protected asset, bound actor, whether third-party code is
   trusted, buggy, or adversarial, and the realistic consequence. Capability is blocking only when it violates
   the accepted threat model; if hostile code is in scope, assess the complete threat.
4. Before removing or normalizing public behavior in multi-author code, inspect its introduction, evolution, and
   consumers. Record known ownership and gate unresolved compatibility intent separately from correctness work.
5. Label claims as confirmed, disproved, or still unverified and retain the
   decisive evidence for each disposition.
6. Resolve open questions into explicit decisions where possible.
7. Include the source audit pointer, confirmed findings, guardrails, a decision
   log, open questions, and which claims still need test evidence.
8. Surface paid services or quotas before scope acceptance, especially model or API evals, paid CI, and hosted
   runners. Separate free local validation from one-time or recurring cost-bearing execution, and obtain explicit
   user acceptance before adding model-backed evals or recurring paid infrastructure.
9. Give every substantive recommendation one disposition in an itemized
   crosswalk: resolved with evidence, accepted into a named chunk, deferred
   with a review trigger, or declined with rationale.
10. Before closing the plan, re-read the source audit and reconcile the crosswalk
   against it. Do not infer audit completeness only from finishing the tasks
   that were transcribed into the execution queue.

At plan creation and resume, verify that every source artifact required by the
exit criteria exists at its recorded path and has the promised visibility and
retention, such as a tracked file or an explicitly external artifact. If a
mandated final reread becomes impossible, restore the original evidence or get
an explicit operator waiver; do not reconstruct missing content and present it
as the source.

When later implementation or product decisions supersede an earlier
recommendation, update that recommendation's original crosswalk entry at the
time of the decision. Record the current disposition, rationale, and evidence
pointer so final closure does not have to infer which intermediate decisions
still apply.

## Review Target Identity

Every asynchronous review request should name the exact artifact set and an
immutable identity, and the response should echo both. Use a commit or tree for
clean tracked content; use a frozen packet copy or content digest for dirty,
ignored, untracked, or otherwise mutable artifacts.

Assess proposed changes to review instructions against the previously accepted contract and current
user authorization. The proposed instructions do not authorize their own acceptance.

For an unstaged patch identity, keep the index clean and run
`${HOME}/.agents/skills/planning-workflow/scripts/patch-identity.rb`. Choose the
review boundary explicitly: omit `--scope` for the complete working patch, or
repeat `--scope PATH` for literal repository-relative files or directories.
Prefer directory scopes when new source or tests belong to the component;
a list of known files cannot detect an omitted new sibling or dependency.
The caller owns scope completeness.

Whole-worktree mode retains per-file `--include-untracked`/`--exclude-untracked`
classification. Scoped mode automatically includes new nonignored files under
its boundaries, ignores unrelated changes, and requires an explicit
`--include-ignored PATH` or `--exclude-ignored PATH` decision for every ignored
file inside scope. It binds the baseline, scope, and ignored-file decisions to
the identity. Use `--help` for combinations and refusal diagnostics. The digest
is printed on standard output; boundary details go to standard error.

Review-target identity covers the files or patch the reviewer saw; it does not
automatically make every scientific input or in-memory object content-addressed.
Keep run provenance separate with fixed inputs, settings, seeds, versions,
schemas, and semantic witnesses. For persistent numerical packets, use
[review-complete checkpoints](numerical-reproduction-work-packets.md#review-complete-checkpoints).
Add digests for data, intermediates, or results only when they are themselves
mutable review targets or an explicit integrity, regulatory, or
costly-regeneration requirement makes the digest decision-relevant.

Before applying findings, confirm that the current target still has the reviewed
identity. When it changed during review, treat the response as stale evidence:
reconcile each finding against the current artifact and rerun a targeted review
where needed. Do not apply or discard a mixed stale response wholesale. If no
stable snapshot can be supplied, serialize patch-and-review cycles.

## Bounded Independent Review

Use this loop only when the operator or active plan requires independent review.
Capture the scoped baseline before implementation, run focused validation, then
freeze the exact review target. Ask for a read-only bounded verdict. Permit at
most the agreed small correction and re-review allowance—one of each when the
operator requests a bounded loop without another limit—and stop on a pass.
Separate blocking findings from optional suggestions. The coordinator verifies them against the frozen target and
contract and owns corrections, plan updates, and consolidated learning-state writes; the reviewer stays read-only.

When a reviewer has completed all available checks and only awaits evidence the coordinator will
supply, return an interim assessment identifying what remains. Resume the same reviewer when that
evidence arrives. Final acceptance remains pending.

When disputing a finding, cite checkable evidence the reviewer could use, such as a source symbol
or recorded requirement; author intent or private context alone does not resolve it. If decisive
context was outside the review packet, identify that limitation and distinguish a document omission,
a missing review input, and an unsupported reviewer inference. Correct the artifact or packet as
appropriate; add explanatory context only when the intended audience needs it. Escalate unresolved
facts or decisions only when they require the owner's authority or knowledge.

Re-review accepted corrections, behavior they could affect, and outstanding findings. Preserve earlier
dispositions unless new evidence changes them, and explain any expansion of review scope. New commits,
reviewers, or sessions do not replenish the agreed allowance.

Recorded mechanisms are never frozen against challenge. A reviewer may require `scope-reopen` when a proven path
plus a capacity or scope adjustment satisfies the objective; splitting or repairing the replacement does not resolve
that finding. If rereview finds defects in correction-introduced machinery that exceeded the accepted remedy, report
one `scope-reopen` recommending reversion or simplification to the minimal correction within the accepted contract;
do not file further repairs against that machinery. Also stop for disputed goals, low-value proof requests, repeated
concerns, or review growth comparable to the work. Compaction before a passing verdict ends the live cycle; no later
session may infer acceptance. Record the frozen target, latest verdict and findings, coordinator disposition,
remediation, and outstanding validation or re-review in the handoff.

When the operator requests several reviewers, give each a distinct contract
against one immutable target and collect the full panel before editing.
Deduplicate compatible findings into one correction pass and re-review the same
corrected identity. Panel size supplies parallel evidence; it does not authorize
serial rewrite loops or proactive reviewer panels for ordinary changes.

## Public API Value Gate

When an audit recommends new public diagnostics, result fields, metadata, or
resource controls, separate technical acceptance from product acceptance.
Retention should identify a recognizable user problem, a concrete action or
decision, a credible interpretation rule, evidence or peer precedent, and the
API, compute, memory, compatibility, and documentation costs. Correctness and
comprehensive tests do not by themselves justify public exposure.

If value remains hypothetical, prefer internalization or removal; do not expand
documentation to manufacture a use case for an already implemented surface.
For existing implementations, perform the disposition review read-only, put
unresolved retention behind an explicit user decision, and separate accepted
cleanup from final documentation into bounded follow-up packets.

## Stabilization Chunks

When a post-cleanup audit mixes small completion defects with broader future
quality work, keep the active cleanup bounded. Add a stabilization chunk for
confirmed finish-hygiene items, and move roadmap, research, or long-horizon
validation work into a separate plan with its own acceptance criteria.

## Review Packets

Make each review packet self-contained. Include the specific questions, applicable constraints,
and only the evidence needed to answer them. Ask which conclusions the evidence supports
and which assumptions, gaps, or risks could change the verdict. Ask for remedies only when
the review scope includes them.

When reviewing correctness, ask whether a new use of an existing value requires a stronger
guarantee. Could an error that once affected only performance now change the result? If so,
look beyond the diff to check how the code establishes the guarantee and what could invalidate it.

Independence concerns who formed the judgment and their prior involvement.
Blinding concerns what information they lacked at that point. A separate
reviewer can know the full history. An author comparing masked variants still
knows their own work. When it matters, report both, including prior context
that could have revealed the answer.

Keep requirements and relevant constraints visible. Where practical, collect
a first assessment before revealing the preferred verdict. For a bug fix,
an independent reader might predict the cause from the contract and reproducer
before seeing the patch. Then compare the prediction with the actual change
and tests. Give full context up front when evaluating integration or tradeoffs
requires it.

When seeking a fresh assessment, include contrary evidence in the initial brief.
If you held back relevant history, save the first judgment, share that history
and ask the same reader what changes and why. An earlier control may settle a
question or suggest a cheaper test. Keep both judgments distinct. The second
provides no independent corroboration.

For consequential changes to authority, installation, persistent state, or unattended execution,
identify how failure would be detected and what reverting the change would fail to undo.

For blinded comparisons, keep scoring categories and evaluator terminology out
of writer-facing cards; express reader actions and choices in ordinary domain
language. Before assigning labels, apply one recorded transform to every arm to
remove condition-linked non-semantic presentation differences, retain the raw
outputs, and inspect the exact rendered packet.

For planned reader-facing documentation, treat the plan as a coverage ledger, not a prose outline.
Let applicable documentation guidance control visible order, terminology, and depth. A cold-reader
packet contains only the rendered artifact, audience, task, reader-facing role, nearby-guide
responsibilities, and scope; withhold implementation sources, plan obligations, and prior reviews,
then reconcile technically. For R package articles, follow
[the staged article review](../../r-docs-pkgdown/references/validation.md#review-planned-articles-in-two-stages).

Before listing findings, ask the cold reader to briefly reconstruct the behavior described, what
happens automatically, and what the reader must do, using only the review packet. For a change,
include relevant current behavior where described. Retain the reconstruction even when there are no
findings. Treat mismatches as findings to investigate against the intended audience and accepted
requirements, not automatic blockers.

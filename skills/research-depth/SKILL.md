---
name: research-depth
description: Deepen research with expert methods, primary material and independent evidence. Use for overlooked approaches, stronger research prompts, or designing and reviewing numerical experiments in any language, including optimizers, embeddings and benchmark workloads. Skip routine lookups and implementation with an established method.
---

# Research Depth

Improve the investigation's ability to answer the user's question. More sources, disciplines, tools,
or output are useful only when they resolve a consequential uncertainty.

## Fix The Objective

Identify the decision or understanding the user wants, the deliverable, and the constraints to
preserve. Distinguish exploring possibilities from testing a claim. Make consequential ambiguities
explicit; resolve what available context can settle before asking the user.

For discovery, consider what question the current plan would miss. Before refining a proxy,
ask what a perfect measurement would change for the intended audience. If the answer is
unclear, revisit earlier puzzles or connect findings across examples. An exhausted example
can leave the larger question open. Explain why a different approach looks promising and
what would make it less interesting.

Deepening the method does not authorize changing the objective, expanding implementation, or
starting external actions. Surface a worthwhile broader question with its payoff and cost when it
exceeds the request, while continuing useful work inside scope.

## Learn The Expert Approach

Name what a strong practitioner would do that the request leaves out: a different problem framing,
assumption to test, source of evidence, or method. Describe the action and its purpose rather than
adopting an expert persona.

When the relevant practice is unfamiliar, disputed, or potentially stale, investigate it before
settling the approach. Find authoritative work relevant to this exact question: original research,
standards, documented practice, reference implementations, or inspectable successful artifacts.
Choose sources for demonstrated relevance and methods rather than reputation alone. Use reviews to
orient the search, then inspect the primary work behind consequential claims, including methods and
limitations. Read enough to explain how the practice would change this investigation; abstracts,
search snippets, and lists of famous experts are insufficient.

During exploratory source discovery, start from useful examples already available and name the
property that makes them valuable. Generalize it into places or ways to search: document types,
repositories, communities, terminology, or links to underlying evidence. Follow the most promising
lead far enough to judge it, then revise priorities from what it reveals. For a concrete example,
see [exploratory source discovery](references/methods-and-evidence.md#exploratory-source-discovery).

When estimating a frequency, distribution or typical effect, define and select eligible cases
independently of the answer you expect. Use searches for a particular outcome to investigate
mechanisms or exceptions. If you cannot establish what the selected cases represent, limit the
claim to those cases.

Choose discovery breadth separately from the material used for synthesis. Broaden search to close
evidence gaps; use original excerpts or whole documents according to what preserves the reasoning
and qualifications needed for the answer. Retain relevant contradictory evidence.

Tie each important methodological choice to inspected evidence or label it as a proposed approach.
Look for credible disagreement and the conditions that explain it. Several sources repeating one
underlying claim do not provide independent support. Bound further reading by the unresolved
decision; do not promise to digest an entire field before making progress.

## Make The Research Design Concrete

Use these decisions to guide an investigation or present them in a compact brief for a requested
research design.

- **Overlooked expert moves:** what changes in the investigation and why it could change the answer.
- **Primary material:** the closest useful evidence, such as source code at a named revision, raw
  measurements, event records, original papers and supplements, or first-hand observations. Identify
  what is available, how derived inputs were produced, and what is missing. Rawness alone does not
  establish quality; validated data may be the appropriate starting point.
- **Methods and tools:** name the analysis, experiment, comparison, or derivation and the tools that
  can perform it here. Connect them to a question, assumptions, and likely failure modes. Compare
  plausible approaches before committing; prefer the simplest one that can distinguish the answers.
- **Outside evidence:** specify what observable result would support, weaken, or refute the claim,
  how it will be obtained, and what it cannot establish. Choose evidence that could expose a
  plausible wrong answer. Model agreement, polished prose, and a self-assigned quality score are
  insufficient.

Bring in another field when its methods address a named blind spot. Explain the transfer and its
limits; assembling fictional specialists or adding disciplines without a purpose does not add depth.

For numerical experiments in any language, read just the section relevant to the comparison.
Keep R package, native build and harness checks with `$r-performance-workflow`.

- [Optimizer rates and momentum](../r-performance-workflow/references/benchmark-evidence.md#optimizer-rates-and-momentum)
- [Scaling and geometry](../r-performance-workflow/references/benchmark-evidence.md#scaling-and-geometry)
- [Comparing fits and embeddings](../r-performance-workflow/references/benchmark-evidence.md#comparing-fits-and-embeddings)
- [Trajectory identity](../r-performance-workflow/references/benchmark-evidence.md#trajectory-identity)
- [Work budgets, workload selection and run order](../r-performance-workflow/references/benchmark-evidence.md#workload-selection-and-run-order)
- [Explaining end-to-end time](../r-performance-workflow/references/benchmark-evidence.md#explaining-end-to-end-time)

For broader questions about controls or interpreting algorithm comparisons, see
[computational research](references/methods-and-evidence.md#computational-and-algorithm-research).
For other design questions, consult [methods and evidence](references/methods-and-evidence.md).

When an authorized review seeks a fresh perspective, use the
[review packet guidance](../planning-workflow/references/audits-and-review-packets.md#review-packets).
Compare the reader's initial and informed judgments against the evidence. Test the uncertainty
most likely to change the decision when feasible. Explain which ideas came from the reader
and which follow-up checks the investigator devised.

## Deliver The Requested Work

When asked to investigate, apply the chosen methods and report the findings. Write a self-contained
prompt when the user requests one or a handoff needs one. State the question to resolve and the
required deliverable. Preserve the user's goal and constraints. Frame proposed explanations as
hypotheses to test. Identify the material, methods, consequential assumptions, and missing evidence.
Specify how to validate the findings and when to stop. Give the researcher concrete actions they
can carry out with the available resources.

Start with a small observation or experiment that can expose a mistaken premise before committing to
an elaborate method. Keep exploratory findings distinct from confirmation: reserve fresh data or a
separate check when a discovery is to be presented as validated. Preserve enough source, version,
transformation, and command information to inspect or reproduce consequential results.

Once you have a tentative recommendation, revisit the user's question. Even if every finding
holds, could a missing comparison or a simpler alternative change the decision? If so, check
it when feasible and revise only as the evidence warrants. If a source cuts off partway through
a set of proposals, recover the missing material before ranking the whole set. Until then,
limit the recommendation to the options you could inspect.

Report findings with their supporting sources or artifacts, meaningful contrary evidence, and the
limits of the checks actually performed. A reproducible calculation can still test the wrong model;
a successful structural check does not establish real-world effectiveness. Where no decisive test
exists, use converging evidence and calibrated uncertainty rather than inventing a binary verdict.

For exploratory work, explain what changed in your understanding or decision and cite the evidence.
If a discovery changes the question, keep the earlier conclusion tied to its original criteria.

Before another experiment, ask what you could learn that would change your mind. Ruling out an
explanation can answer the question even when the implementation stays the same. Stop when the
evidence answers the user's question at the needed confidence or progress depends on unavailable
material or a new scope decision. Name any remaining uncertainty and what would resolve it.

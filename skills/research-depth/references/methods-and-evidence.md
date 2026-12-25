# Choosing Methods And Evidence

Use these examples when the research question leaves the method or the validation unclear. They
illustrate evidence boundaries, not required toolkits or additional work for every investigation.

## Computational And Algorithm Research

Start from the original specification or paper, its supplements and implementation, the relevant
source revision, and representative inputs. Determine whether the question concerns mathematical
correctness, implementation fidelity, performance, or usefulness; each needs different evidence.

For a design from first principles, start with the objective and what the method can observe
when it must decide. What follows under the ideal model? Which distinctions survive finite
precision, and which choices still need a heuristic or another observation? Explain what users
can apply now. Judge changes to existing defaults separately.

A numerical method may need a derivation, a trusted reference comparison, and adversarial inputs
covering its assumptions. A performance claim needs semantic equivalence plus a comparable baseline
on relevant workloads. A discovery made by tuning on one dataset needs fresh evaluation before a
generalization claim. Choose checks that bear on the actual claim rather than requiring them all.

The measured program, input provenance, configuration, and uncertainty matter. A fast microbenchmark
does not establish a whole-operation improvement, and agreement with an implementation sharing the
same defect is weak independent evidence.

**Who would benefit?** A method can fail as a drop-in replacement yet solve a specialist problem.
Test it at the intended scale. Could users recognize when to choose it or detect and recover from
failure? For a default, weigh gains on representative workloads at realistic settings and budgets
against serious harm even to small groups. Correctness and documented guarantees always apply.

Before dismissing a method over a difficult case, compare credible peers on that case as users
would run them at comparable quality or cost. Keep cases that distinguish explanations even if a
smaller suite preserves broad rankings. To estimate how often a failure occurs, sample inputs
independently of the outcome. Varying seeds on one input tests sensitivity to randomness.

**What explains the gain?** Keep the original comparison. To isolate a component, match other
consequential settings and try giving the component to a strong, simpler competitor or using it
on its own. Check which cases still benefit.

**Does the proxy predict what matters?** Inspect actual outputs for both false reassurance and
missed successes. Trace the same observations or relationships through the computation. Where
was information lost, how far did the damage spread and what remains usable? A success despite
a suspected defect challenges the claim that it always causes failure. A failure without it
challenges the claim that it explains every failure.

State what each control preserves and what it changes. A control that rules out one defect
can still change the outcome users care about. When comparing solvers, check the quality of
the returned solution independently of the stopping rule before crediting an earlier stop.

Keep the original cases fixed to explain a change. If the claim extends beyond them, check
the wider population for new failures or a shifted boundary. Identify which cases gained
and which lost. Treat new discoveries as exploratory until checked on fresh evidence.

**Would acting on an estimate help?** Test what a perfect choice could achieve. For example,
at a fixed quality target, compare the best fixed solver with the cheapest qualifying solver
for each problem in hindsight. The gap bounds savings from choosing once per problem among
those solvers on that sample. Switching mid-run can change the trajectory and falls outside
that bound. Can the available signals distinguish the cases at decision time? Measure the
actual policy including mistakes and overhead.

**When could a component first matter?** Identify the first decision it could affect and which
runs reached it. Count opportunities to observe the effect. Many configurations can share one
early exit before their updates differ. Keep all eligible runs in the end-to-end comparison.

When a comparison depends on matching or varying a setting, check it where the implementation
uses it. Choose a case where the requested value and the default should produce different steps
or amounts of work. For a claim about different random starts, compare the actual starting
values. A native solver may use its own seed.

Where feasible, replay alternatives from the same state. Compare immediate cost, subsequent
progress and the result at the relevant budget or target. To explain particular past cases,
check that replaying each unchanged configuration reproduces its original results on those
cases. A fresh seed can give repeatable answers while changing which cases fail. If the
original results cannot be reproduced, limit attribution to the new comparison.

Rescore saved endpoints to ask whether they met the target. Rerun to see how corrected
information affects decisions.

If a budget can change preparation, the schedule or which step is accepted, run with that
limit in force. A longer run's trace shows its progress by that point. Even identical trials
can lead to different accepted steps and returns at the limit.

For equivalent formulations, separate what should stay invariant in the mathematics, the
algorithm and the stopping rule, then check what finite precision preserves.

Distinguish what the method reached, what it could recognize at the time and what it returned.
Before changing the search, check whether the return contract permits recovering a better result
from information already available.

## Literature And Explanatory Research

Use reviews to locate the debate; inspect original studies, definitions, methods, datasets, and
supplements for claims that decide the answer. Track whether seemingly separate accounts descend
from the same source. Compare competing explanations and the populations or conditions each covers.

For a bibliography with a historical cutoff, cite a version available by that date. Take the
byline and page range from the edition readers will open. When linking to a passage, figure, or
table, open the linked page in that copy and check that it shows the cited material.

Adding distractors while holding answer-bearing evidence fixed tests resistance to distraction
([Lost in the Middle](https://arxiv.org/abs/2307.03172)). It does not establish how many studies a
literature synthesis needs. Distinguish finding necessary evidence, answering correctly, supporting
individual claims, and covering the question. Scores that exclude abstentions and scores that count
all questions can favor different context sizes ([PaperQA2](https://arxiv.org/abs/2409.13740)).

For a causal question, distinguish an association from a design that identifies the proposed cause.
For an unresolved theoretical question, a derivation or counterexample may be more useful than more
citations. When direct testing is unavailable, explain which independent evidence converges, which
conflicts, and how much uncertainty remains. A reputable citation does not settle applicability.

## Exploratory And Workflow Research

When the goal is to find a promising direction, judge whether the research separates alternatives
and exposes consequential unknowns. New hypotheses are useful outputs without being confirmed facts.
Use a small discriminating prototype or observation to decide where deeper work is justified.

For a skill or workflow, source validation establishes packaging and consistency. Evidence of useful
behavior requires observing realistic tasks and their outcomes. Derive success criteria from the
user's objective before inspecting outcomes; an agent following every instruction may still fail the
task. An independently performed attempt can reveal an authoring problem, but does not alone prove
repeatability or improvement over the previous approach. Delegation still requires applicable
authorization; this skill does not itself authorize additional agents.

Compare workflows from the first point where they can differ. To test a follow-up review,
start from the same draft. If the original prompt asks for a second pass, compare runs from
the start because the request could change which evidence the author gathers. Keep effort
comparable and count errors introduced as well as errors corrected.

### Exploratory Source Discovery

An article connecting a specific agent failure to its issue and corrective PR is a useful seed
because it exposes the trigger, mechanism, and observed outcome. Follow those artifacts, then use
the terminology and document types they reveal to find comparable evidence in other implementations.
An unsupported claim may warrant deprioritizing a lead; a contradictory result may deserve deeper
attention. If links keep returning to one community, try a different source type or a credible
competing account. Keep enough working state to avoid repeating searches and preserve consequential
open questions.

## Origins And Design Choices

Felix Rieseberg's [How to be more ambitious](https://felixrieseberg.com/how-to-be-more-ambitious-a-tutorial-for-humans-with-models/)
distinguishes changing the goal's level, deepening the work, and drawing on other fields. Its depth
prompt, together with the user-supplied Shardiban adaptation, motivates the expert-practice,
primary-material, methods, and outside-evidence brief. This skill centers depth; changing the goal
requires the user's direction, and adding a field needs a concrete contribution.

The National Academies' [Reproducibility and Replicability in Science, executive summary](https://www.nationalacademies.org/read/25303/chapter/2)
distinguishes rerunning computations with the same inputs, studying the question with new data, and
generalizing beyond the studied setting. It also emphasizes uncertainty and cumulative evidence.
These distinctions inform the limits attached to validation here; they are not a universal demand
for a new replication study.

The bounded search, stopping criteria, source-quality checks, and separation of exploration from
confirmation are design choices for making the proposed prompt usable as a recurring research
workflow. The essay and supplied tweet motivate the skill; they do not establish its effectiveness.

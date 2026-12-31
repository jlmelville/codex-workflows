# Private research records

Preserve what someone resuming from source and existing records would have to
rediscover. Routine validation and repeated conclusions need no new record.
Keep substantial new evidence even when it confirms the decision. Use the
[private project directory](../SKILL.md#private-project-lookup) within the authorized
scope. Sharing between machines does not authorize publication.

- **New evidence.** Reuse a suitable report. Give independent studies their
  own directories. Preserve the question, controls, results (including negative
  findings), limits and replay instructions. Link the study from the most
  relevant brief or catalogue.
- **Project brief.** When the answer, decision or handoff changes, rewrite
  the relevant brief or plan in place. Lead with the decision and next useful
  action, or why to stop and what would justify reopening the question.
  Link the evidence. If completed investigations obscure that choice, keep
  their reasoning in linked accounts so a reader can resume without reading
  the history. Preserve the original scope of dated accounts and link later
  corrections from the current record. When work lands, update any provisional
  revision or status in place.
- **Cross-project findings.** When a finding changes how another project
  should approach a question, check the relevant topic even outside a rotation.
  If another writer owns the synthesis, flag the implication and evidence
  for them. Otherwise, when authorized, revise the topic to distil the findings.
  When a recurring question warrants its own note, create it in `topics/` and link
  it from `topics/INDEX.md`. Keep decisions and unfinished work in the
  relevant project briefs.
- **Research overview.** Weigh findings together, including disagreements.
  Update `RESEARCH.md` only when the wider understanding changes. Explain
  which outcomes matter and why, what advice follows and where it applies.
  Keep proposals distinct from agreed directions. Link earlier results
  when they explain a change of mind.
- **Navigation.** A small project can keep its answer in `INDEX.md`. Where a
  brief owns the answer, change the index only when the route changes.

Before saving a synthesis, recheck the briefs behind current decisions and
open questions. Link specific findings to the supporting studies and use the
current brief for where to resume. After reorganising material, follow affected
links in both directions. Check that readers still find the promised reasoning
even when an old heading or anchor survives.

Growth can bury the question and exhaust a reader's attention. Never cut
to a size target. As you integrate findings, ask which earlier conclusions
still help a returning reader make the next decision. Distil overlapping
explanations, keep numbers and caveats that affect the answer, and leave
methods open unless the choice matters. Move details needed only for
specific work to linked studies or specialist notes.

As evidence accumulates, reconsider document boundaries for briefs, plans,
topics and specialist comparisons alike. Which questions do readers pursue
together? Which answers could change independently or have different
maintainers? Split or combine accounts when that makes them easier to consult
or keep current. Keep findings together when their interaction explains the
result. When separating them, leave a short synthesis with links that tell
readers which question each account answers.

Organise a topic around recurring questions. The topic itself should explain
how to approach each question, why the advice helps and where it breaks down.
Prefer examples that challenge an intuition or distinguish competing explanations.
Preserve evidence, failed approaches and counterexamples that another investigator
would struggle to reconstruct.

Link directly to an existing study or section when it answers the question.
If a comparison needs several studies, a worked calculation or substantial
qualifications, consider giving it a separate account. Link it from the
question it answers so readers can retrieve that comparison and its evidence
without loading unrelated material.

Identify the source revision and uncommitted dependencies. Keep reviewed scripts, patches against
known revisions, input identities and compact measurements with the report. When regenerating a
small fixed selection requires an expensive run, save the selected links or group memberships
alongside the recipe. A checksum can verify the selection but cannot reconstruct it.

In replay instructions, run [private project lookup](../SKILL.md#private-project-lookup) from
the receiving checkout. Resolve shared files relative to the directory it returns. Name any
required local archives separately.

Run from native scratch storage. Leave builds, caches, bulk inputs and raw outputs local by
default. Identify missing dependencies and any irreplaceable local evidence. Exclude credentials,
runtime logs, connection details and material outside the permitted scope.

Use relative links and check that the project index leads to the result.
When switching machines let sync finish, reconcile any conflicts, and have one
writer per shared document. If a handoff needs every linked file, compare the
expected names and sizes with the destination listing before reporting it
complete. A local checksum covers the source copy. If you can check only the
cloud folder, leave availability on the receiving machine unconfirmed.

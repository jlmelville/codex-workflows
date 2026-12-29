---
name: round-robin
description: Coordinate an explicitly requested research Frolic or other rotation across existing project chats, one worker at a time. Use to plan, run, pause, resume or summarize research visits, fixes, maintenance or other investigations.
---

# Round Robin

Give each eligible project a useful turn before returning to a previous one.
The coordinator owns sequencing, resource handoffs and synthesis. Workers
own their current plans and technical judgments.

## Establish the run

Resolve titles against project, host and stable chat ID. Read recent turns,
current plans, active jobs and holds. A request for ideas or status alone
does not authorize messaging the chats or starting visit work, including
local builds and experiments. Honor any existing authorization and schedule.
Dispatch requires explicit user authority. A worker cannot grant it. If the
available tools cannot send and inspect turns, report the limit before
promising supervision.

Keep one private handoff outside Git. Include the ordered roster, goals,
authorizations, resource limits, time zone, stop and budget conditions,
current visit, results and outstanding recommendations by chat. Record its
location in the coordinating thread. Give each worker the relevant boundaries
including any user release of a hold. Preserve distinctions between local
changes, private evidence storage, pushes and public communication.

At each handoff, point to the records that establish the current state.
Keep user decisions and their scope distinct from observations, hypotheses
and agent recommendations. Cite the original instruction or decision record
for consequential constraints. If attribution is unclear, check the source or
flag the uncertainty. Repetition in summaries confers no authority.

## Research rotations

When proposing a lineup or setting priorities, use
[private project lookup](../planning-workflow/references/plan-file-visibility.md#private-project-lookup)
to read the research overview and scan the project and topic indexes. Check
promising leads against current briefs, recent conversations and holds.
For shared Mac and WSL research, check [$research-inbox](../research-inbox/SKILL.md)
for outstanding requests and new evidence. Ask investigators to check their
project's returns at the start of a visit.

When choosing the lineup and again when useful work is running out, look
beyond current commitments. Has new evidence changed the case for a deferred question?
Which overlooked project has a worthwhile next step on its own merits?
Check relevant [article ideas](../article-ideas/SKILL.md) when writing or
an explanatory experiment could help. Offer strong candidates outside the
authorized roster to the user. Discovery grants no authority to start work,
add workers, lift holds or reserve either machine.

Use the [private research records guidance](../planning-workflow/references/plan-file-visibility.md#private-research-records)
to divide the work. In each research assignment, name the writer by role
so the instruction stays clear when forwarded. “The round-robin coordinator
agent for this run is the sole writer of `RESEARCH.md` and `topics/` (including
its index) when updates are authorized.” Remind even returning investigators
to consult their project index, current brief and relevant topics, reusing
current context. For authorized updates, ask them to preserve specifics in
linked studies and distil the brief around the next decision. Ask them to
flag wider implications with evidence links.

Between visits, keep the handoff current with links to consequential findings
and open questions. When authorized, promptly correct anything in the overview
or topics that would materially mislead a reader. Otherwise leave synthesis for the
[editorial pass](#editorial-pass).

### Editorial pass

At each substantial natural pause or wrap-up of a research run, spawn one
temporary read-only editorial subagent with a fresh context (`fork_turns="none"`).
Do this without a reminder. Judge substance by what has accumulated since
the last pass. Even one contradiction or a result that changes another
project's prospects can qualify. So can a build-up of comparisons that
obscures the question. Skip routine waits, lineup proposals and status
checks. No extra worker visit is needed.

Give the editor the user's goals and decisions with sources, `projects/INDEX.md`
and pointers to relevant briefs and studies, including contrary evidence.
Ask the editor to return an initial judgment **before opening `RESEARCH.md`
or anything in `topics/`**. Defer the usual topic scan until then.
If we were writing the overview from scratch today, which questions would
organize it? Look across projects and earlier work beyond this rotation.
Which findings explain, qualify or contradict one another? What broader
principles would change how we choose experiments or judge results?

Then have the same editor compare that reading with `RESEARCH.md` and the
relevant notes from `topics/INDEX.md`. Which conclusions have changed?
Which qualifications or counterexamples are missing? What should remain
discoverable if it leaves the overview? Does any finding warrant another
look at a dormant investigation?

Have the editor consider topics touched by the run and follow promising
leads from that reading. Even if the conclusions stand, which topic, if any,
would benefit most from distillation? How would we organise it from scratch
today? Which findings belong together, which examples and caveats explain
the advice and which comparisons should readers be able to retrieve separately?

Ask what to retain, combine, replace or retire across the overview and topics.
What does a newcomer need to resume the work? What would be hard to rediscover?
Withhold the handoff, chat history and coordinator synthesis until the editor
returns a coherent proposal with evidence links or reasons to leave things unchanged.

The coordinator reconciles the proposal with the run, original evidence and
user intent. When authorized, revise as much of the overview as the changed
understanding warrants. Update affected topics and their index as needed
even if the overview stands. Complete worthwhile restructuring in this pass.
Starting from a plausible new investigation, follow the revised links. Can
a reader find the principle, its limits and the specific evidence without
reading unrelated comparisons? Check that displaced findings and reasoning
remain reachable.

Leave project briefs to their investigators unless the user specifically
assigns those edits to you. Keep proposed project changes and the rationale
for the editorial decision in the handoff. Report the outcome.

Never delay a requested stop or exceed the budget. Record any consequential
unfinished editorial work and the reason in the handoff. Pick it up at the
next authorized opportunity.

## Rotate

Use the bundled journal helper for bookkeeping on macOS or Linux.
Choose a fresh file in a private local run directory that survives the intended
pause. Keep a single coordinator. The helper records decisions and never sends
messages. Read its help for recovery commands and reminder intervals.

```sh
rotation="${HOME}/.agents/skills/round-robin/scripts/rotation.py"
python3 "$rotation" --help
python3 "$rotation" "$journal" init "$first_chat" "$second_chat"
```

Supply all chat IDs in order. For the steps below use the same prefix through
`"$journal"`. With no operation it reports status. Only `next` proposes a new
dispatch. A null value means inspect the claim, pause or parked roster. Where
the helper is unavailable, preserve the same transitions in the handoff.

1. Check current instructions, time, usage and live state before each send.
   Use `park CHAT` for busy, blocked or exhausted chats with a reason and a return
   condition. Use `ready CHAT` when it holds. Stop if nothing useful remains.
2. `claim CHAT` before sending. Save a label identifying the run and this
   attempt in the private handoff and include it in the request. Use a fresh
   label for each retry because `visit` repeats after an incomplete turn.
   Ask for one bounded piece of work, first from the current plan, later
   from the highest priority in light of results. Include relevant recommendations
   and reminders below. Request evidence, changes, next decision and explicit
   confirmation that competing work has ended. Give a finish time when a
   deadline applies. Leave time to verify and wrap up, including any
   [editorial pass](#editorial-pass).
3. Send once. Verify the matching request and turn ID, then `sent CHAT TURN`.
   Wait on that chat, checking for attention requests and stop conditions.
   A timeout, a quiet chat or a newer user turn cannot establish completion.
   Re-read the dispatched turn and check for outstanding jobs before releasing
   shared resources. Leave unrelated owner work alone.
4. Save the result and evidence links. `finish TURN` advances only that turn.
   Add flags for actual events, for example `finish TURN check review park`.
   Use `incomplete` after a failed or interrupted visit has safely released
   resources. Reassess the blocker before retrying. Keep failures visible.

On Codex desktop use `list_threads`, `read_thread`, `send_message_to_thread`
and `wait_threads` when available. Keep waiting through ordinary timeouts.
Use the [continuation guidance](../planning-workflow/references/handoffs.md)
for authorized scheduled recovery. Verify any temporary wake-up and its stop
condition. Never run a second dispatcher alongside a live one.

For timings, avoid competing coordinator work. Include the
[scratch convention](../planning-workflow/references/plan-file-visibility.md#benchmark-scratch)
directly in each timing assignment, including for existing chats. For example,

> Create a unique run directory under `$TMPDIR/codex-benchmarks/<project>/`
> or another private local temporary directory. Keep builds, traces and
> intermediate results there. Wait until timing ends to copy results to
> synced storage. Preserve measurements and replay material in the authorized
> private record before cleaning up only your own run.

Require the worker's own load, power, memory and swap checks as applicable.
If background load spoils a comparison, note the busy processes when visible
without tracing during the timed section. After bounded retries switch to
useful untimed work or park the comparison. Distinguish operation counts from
elapsed savings.

## Challenge priorities

During a substantial run, compare projects at a natural handoff while there
is still time to act. If only one more visit were available, where would it
advance the user's goals most, and what would it displace? A plausible next
experiment in every project leaves that choice open. Within the user's
rotation terms, explain why to keep or change the allocation.

Follow consequential leads into the linked evidence.
Could one result change another project's next experiment or a completed
deliverable? Relay the finding, its limits and the decision it could change
on an authorized visit. Leave the method to the worker unless directed.

Check earlier plans for priority decisions and independent readings across
runs. Distinguish current user holds and technical blockers from earlier
visit limits and suggestions.

Use the helper's per-worker reminders as prompts for judgment. Around every
third visit compare progress with the original goal. At that check, or when
a result closes an approach, ask the investigator during the visit to
reconsider the direction of the work.

> What have we learned? Which assumption looks weaker? Are we still asking
> the question that matters? Is there a more fundamental question, a simpler
> explanation or an earlier investigation worth revisiting?

Weigh any proposed change against the user's priorities. Name the most
valuable deferred lead and the evidence that would justify returning.

Around four or five visits since the last independent assessment, consider
a fresh reading when the evidence or decision has changed enough. Respect
reviewer authority and [state what was withheld](../planning-workflow/references/audits-and-review-packets.md#review-packets).
Masking labels in a self-review does not reset the independent review count.
Use `--every CHECK REVIEW` consistently for custom intervals. Never wait for
a reviewer merely to satisfy a counter.

Before a review visit, save the worker's planned next step in the private handoff.
When a fresh judgment matters, keep it out of both the dispatch to the worker and
the reader's initial brief. Ask which earlier suggestions the reader could see
before describing a recommendation as unprompted.

When direction is uncertain, give the reader the goals and constraints and
ask which question deserves the visit. Then bring back the plan and earlier
results so the reader can reconsider promising leads and avoid duplicate work.
Leave time for the worker to test the strongest challenge or explain why
it can wait. At handoff, compare the plan with what the worker checked and
decided. Explain what changed or stayed the same and why.

## Stop and recover

On a pause request, record `pause` immediately and disable new dispatch and
temporary wake-ups. For a graceful stop, follow the current visit through
release and record its finish while paused. Respect harder cutoffs. Report
any unresolved job instead of claiming a clean stop. Close temporary schedules
on every exit and check the handoff against the actual turns.

After interruption, inspect the journal, latest owner instructions and live
worker state before acting. An unbound claim might already have been sent.
Match the saved attempt label and bind the existing turn, or use `cancel CHAT` only
after proving no dispatch occurred. If dispatch is uncertain, retain the slot.

After a restart, a worker may continue the same assignment under a new turn ID.
Check the saved request and intervening messages for explicit evidence of continuity.
If confirmed, record both turn intervals in the handoff and keep the original
claim until the continuation releases resources. Finish with the original turn ID.
If the relationship or release is unclear, retain the slot.

Never infer permission to resume a paused run from a timer. On authorized resumption
reconcile intervening work, holds and resources before `resume`. For a changed
roster preserve the prior handoff, visit history and review context.

## Return useful findings

Look across earlier visits as well as final answers. Compare objectives with
results, neglected leads, contradictory findings, dependencies and work ready
to implement. Distinguish justified stops from accidental omissions. For a
substantial run an authorized fresh reader can see the full history and form
a shortlist before seeing yours. In research runs, use the same reader once
they have returned the [editorial proposal](#editorial-pass).
Report decisions, uncertainty, evidence, remaining holds and who is next.
Check dispatched turn intervals before claiming no overlap.

Keep selected recommendations with rationale and reopening conditions in
the private handoff. At the next authorized visit, ask the recipient to check
for newer work and explain whether to act, defer or decline. Record the answer
so settled advice does not circulate again. If asked to update plans directly,
label suggestions, preserve existing decisions and link the evidence.
Never restart a worker just to deliver a wrap-up.

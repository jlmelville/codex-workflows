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
location in the coordinating thread. Give each worker the relevant boundaries.
When a hold ends, tell the worker which hold, who authorized its release and
when it took effect. Resuming the rotation alone leaves project holds in force.
Preserve distinctions between local changes, private evidence storage, pushes
and public communication.

At each handoff, point to the records that establish the current state.
Keep user decisions and their scope distinct from observations, hypotheses
and agent recommendations. Cite the original instruction or decision record
for consequential constraints. If attribution is unclear, check the source or
flag the uncertainty. Repetition in summaries confers no authority.

## Research rotations

For a research lineup, visit or synthesis, follow the
[research procedure](references/research.md). Check project records, returns
and deferred leads before allocating visits. Discovery never authorizes dispatch.
When updates are authorized the coordinator is the sole writer of the overview
and topics. Name that role in every research assignment.

At a substantial research pause or wrap-up, reserve time for the
[editorial pass](references/research.md#editorial-pass). Have a fresh read-only
editor form an independent judgment before seeing the current synthesis.
Respect stops and budgets even when that leaves editorial work outstanding.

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
   In an ongoing rotation, use checkpoints and the end of each round to
   reassess priorities. Continue with authorized work unless a stop condition
   or budget limit applies.
2. `claim CHAT` before sending. Save the returned `attempt` in the private
   handoff and include it verbatim in the request. With no helper, create a
   fresh label for every attempt. A retry can repeat the same visit number.
   Ask for one bounded piece of work, first from the current plan, later
   from the highest priority in light of results. Include relevant recommendations
   and reminders below. Request evidence, changes, next decision and explicit
   confirmation that competing work has ended. Give a finish time when a
   deadline applies. Leave time to verify and wrap up, including any
   [editorial pass](references/research.md#editorial-pass).
3. Send once. Match the request label and turn ID in the worker history,
   then record `sent CHAT TURN ATTEMPT` using the label from that request.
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
Match the saved attempt label and bind the existing turn. Use
`cancel CHAT ATTEMPT` only after proving no dispatch occurred. If dispatch
is uncertain, retain the slot. A journal label alone cannot prove delivery.

For a claim made before the helper issued labels (`attempt` is null), match
the original handoff label as before and omit the final argument to `sent`
or `cancel`. Once a new claim is recorded, keep using the updated helper
for that journal.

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
they have returned the [editorial proposal](references/research.md#editorial-pass).
Report decisions, uncertainty, evidence, remaining holds and who is next.
Check dispatched turn intervals before claiming no overlap.

Keep selected recommendations with rationale and reopening conditions in
the private handoff. At the next authorized visit, ask the recipient to check
for newer work and explain whether to act, defer or decline. Record the answer
so settled advice does not circulate again. If asked to update plans directly,
label suggestions, preserve existing decisions and link the evidence.
Never restart a worker just to deliver a wrap-up.

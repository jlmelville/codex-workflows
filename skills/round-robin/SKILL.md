---
name: round-robin
description: Coordinate an explicitly requested research Frolic or other rotation across existing project chats, one worker at a time. Use to plan, run, pause, resume or summarize research visits, fixes, maintenance or other investigations.
---

# Round Robin

## Establish the run

One coordinator manages resources and synthesis. Rotate eligible projects before repeats.
Workers own plans and methods. Resolve titles by project, host and stable ID. Check recent turns,
plans, jobs and holds. Honor existing schedules and authorizations. Dispatch requires explicit user
authority. Status, ideas, discovery and worker consent alone allow neither contact nor visit work.

Link one private handoff outside Git from the coordinating thread. Track roster order, goals,
permissions, resource limits, time zone, stops, budget, current visit, results and recommendations
by chat. Cite current evidence and the source of consequential instructions at each handoff.
Separate user decisions and their scope from observations, hypotheses and advice.
Check or flag uncertain attribution even if summaries agree.

## Rotate

On desktop use `list_threads`, `read_thread`, `send_message_to_thread` and `wait_threads` when
available. Disclose messaging or inspection gaps before promising supervision. On macOS or Linux
initialize a fresh private local journal that survives pauses. Supply all chat IDs in order.

```sh
rotation="${HOME}/.agents/skills/round-robin/scripts/rotation.py"
python3 "$rotation" --help
python3 "$rotation" "$journal" init "$first_chat" "$second_chat"
```

Reuse the prefix through `"$journal"`. The default shows status. Only `next` proposes dispatch.
If null, inspect the claim, pause or parked roster. Without the helper, record the same transitions
privately with fresh attempt labels.

1. Before sending, recheck instructions, time, usage and live state. Use `park CHAT` if busy,
   blocked or exhausted. Record why and when to return. Use `ready CHAT` when that condition holds.
   Reassess priorities at checkpoints and round ends. Continue authorized work unless a stop
   condition or budget limit applies. Stop when nothing useful remains.
2. `claim CHAT`. Copy `attempt` verbatim into the handoff and request even on same-number retries.
   Assign one bounded step, initially from the plan, then by updated priority. Resuming the
   rotation leaves project holds in force. When a hold ends, tell the worker which hold, who
   authorized its release and when it took effect. Include permissions for local edits, private
   storage, pushes and public communication, plus relevant advice and reminders. Request evidence,
   changes, the next decision and explicit confirmation that competing work ended.
   Give finish times allowing verification, wrap-up and editing before deadlines.
3. Send once. Match the request label and turn ID in history before `sent CHAT TURN ATTEMPT`.
   Wait through timeouts, monitoring attention requests and stops. Silence or newer user turns
   cannot prove completion. Reread the assigned turn and check jobs before release. Leave unrelated
   owner work alone.
4. Save results and evidence links. After release, use `finish TURN` with flags for actual events
   (`check`, `review`, `park`). Use `incomplete` for interruptions or failures. Keep failures
   visible and reassess blockers before retrying.

## Stop and recover

On request immediately `pause`, disabling dispatch and temporary wake-ups. For graceful stops
record the finish after release while paused. Honor harder cutoffs. Report unresolved jobs.
Verify wake-ups and stops for [authorized recovery](../planning-workflow/references/handoffs.md).
Close temporary schedules and reconcile turns with the handoff on every exit.

After interruption inspect the journal, latest owner instructions and live workers first.
A claim alone cannot establish delivery. Match the saved label to the request and bind the
existing turn. Only proven non-dispatch permits `cancel CHAT ATTEMPT`. For legacy null attempts
match the original handoff label and omit ATTEMPT from `sent` or `cancel`. Keep using the updated
helper after new claims.

For changed turn IDs verify explicit continuity from the saved request and intervening messages.
Record both intervals in the handoff. Keep the claim until the continuation releases resources.
Finish with the original turn ID. Retain the slot if dispatch, continuity or release is unclear.

Only `resume` with authority after reconciling work, holds and resources. Timers grant no authority.
Preserve the handoff, history and review context across roster changes.

## Research rotations

Follow the [research procedure](references/research.md) for lineups, visits and synthesis. Check
records, returns and deferred leads before allocation. In each research assignment, name the
coordinator as the sole writer of the overview and topics when updates are authorized.

### Editorial pass

At substantial research pauses and wrap-up, reserve time for the
[editorial pass](references/research.md#editorial-pass). Have a fresh read-only editor form
a judgment before seeing the current synthesis. Respect stops and budgets. Record unfinished work.

## Timing assignments

Avoid competing work during timings. Include the
[scratch rules](../planning-workflow/references/plan-file-visibility.md#benchmark-scratch)
directly in every timing assignment. Require workers' own load, power, memory and swap checks
as applicable. Note visible interference without tracing during timing. After bounded retries,
switch to untimed work or park. Distinguish counts from elapsed savings.

## Challenge priorities

During substantial runs, justify allocation at a handoff while there is time to act. Within
the rotation terms, where would one more visit help most and what would it displace?
Check earlier decisions and reviews. Separate holds and blockers from past limits and advice.
Trace consequential leads to evidence. Relay implications for other projects or deliverables,
with limits, on authorized visits.

Around every third visit per worker or when an approach closes, ask the investigator to revisit
goals, progress, assumptions, simpler questions and earlier work. Weigh changes against user
priorities. Name the strongest deferred lead and what would justify reopening it. After four or five
visits since the last independent review, consider another if warranted and authorized. Never count
self-review or wait for quotas. Use custom `--every CHECK REVIEW` consistently.

Save the worker's next step in the handoff before review. For a fresh judgment, withhold it
from both the dispatch and the initial brief.
[Report withholding](../planning-workflow/references/audits-and-review-packets.md#review-packets).
Ask which suggestions were visible before claiming unprompted advice. If direction is unclear,
first ask which question deserves the visit from the goals and constraints alone. Save the answer.
Then give the same reader the plan and prior results, including contrary evidence. Ask what changes
and which checks would repeat earlier work.
Allow time to test the strongest challenge or explain why it can wait. At handoff compare the
plan with what the worker checked and decided.

## Return useful findings

Compare history with goals for omissions, contradictions, dependencies, actionable work and
justified stops. For substantial runs an authorized fresh reader can shortlist from history before
seeing yours. In research runs, reuse the editor after the proposal. Verify turn intervals
before claiming no overlap. Report decisions, uncertainty, evidence, holds and next worker.

Save advice, rationale and reopening criteria. At the next authorized visit ask the recipient
to check newer work and justify acting, deferring or declining. Record the answer to retire settled
advice. If asked to edit plans, label advice, preserve decisions and link evidence. Never restart
a worker solely for wrap-up.

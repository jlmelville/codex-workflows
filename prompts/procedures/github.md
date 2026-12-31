# Shared GitHub procedures

Use the invoking prompt's approved host, account, scope, actions, deadline and
completion checks. These procedures grant no additional authority.

## Verify access

Before discovery or maintenance changes, run `gh auth status --hostname HOST`
and `gh api --hostname HOST user --jq .login` with the approved host. Verify
the expected account and required repository and workflow access (`repo`
and `workflow` scopes for OAuth tokens). Do not expose token values.

If a check fails inside the sandbox, retry with approved network and system
credential-store access before concluding that the credential is invalid. If
access still cannot be verified, stop and report the concrete failure and
needed `gh auth login` or `gh auth refresh` step. Verify access after any repair.

Prefer `gh` and target the configured host explicitly. Use a connected GitHub
app or direct API only when `gh` cannot perform a required operation. Report
the fallback and its reason. Guard authorized merges with the validated head SHA.

Before a write, retain the target, intended change and relevant starting
state. After an interruption or lost response, apply the
[GitHub write retry rules](../../skills/dependabot-pr-maintenance/SKILL.md#retrying-github-writes)
before repeating the action through any tool.

## Preserve local work

Use `${HOME}/.agents/skills/dependabot-pr-maintenance/scripts/checkout-state.py`
for Git inspections of existing checkouts, including in subprocesses.
Run `snapshot CHECKOUT...` before Git inspection and save the complete JSON
in a fresh private file outside the inspected checkouts. Use
`inspect CHECKOUT remotes` to identify a repository. See `inspect --help`
for other views. Keep raw output private, including any credentials in remote URLs.
Perform unsupported operations and any index writes in disposable clones.
Never change Git configuration to protect an inspection.

Run `compare --file SNAPSHOT` against each original snapshot after the last
inspection, even if work stops early. An incomplete snapshot or comparison
cannot establish preservation. Even a metadata-only index change counts
as a difference. Report it and distinguish concurrent activity from this
run's changes.

Preserve existing files, index, stashes, local branches and commits. Use the
checkouts only for discovery and instructions. Do not pull, stash, reset,
clean, switch branches or fast-forward them. A dirty, diverged or outdated
checkout does not disqualify a repository.

Use disposable standalone clones under a fresh temporary directory for
refresh, validation and authorized edits. Use the revision specified by the
invoking prompt. Remove only temporary resources created by this run.

## Continue across waits

Preserve the original deadline and retry limits across turns. Keep checking
in the current chat when runtime policy disallows scheduling checks for a
specific job. Continue independent work between checks. Pending checks alone
are no reason to yield.

For scheduled continuation or an interruption handoff, save one private
continuation record outside Git. Include scope and authority, deadline, retry
counts and limits, pending items, PR heads and bases, commits, expected
workflows and run IDs, completed validation, next actions, clone and snapshot
paths, and any evidence required by the invoking prompt.
For unresolved writes, carry forward the target, intended change, starting
state and what is known about dispatch so the next turn can check the outcome.

When scheduled continuation is permitted and another turn is needed, use the
app's automation tool to check every ten minutes within the same deadline.
Reuse one temporary heartbeat in this chat for the run. Leave recurring
automations unchanged. Include the record's absolute path in the heartbeat
prompt and save the automation ID in the record.

Verify active state and next run time with timezone through the automation
tool after creation or edits. Check that the next run fits the deadline.
Creation without a confirmed next run leaves resumption unverified. If the
chat is interrupted without confirmed resumption, report pending work and
the gap in follow-through.

On resumption check the latest record and deadline first. Re-read changed
or unavailable guidance. Resume only recorded work. Refresh account, PR,
head/base and CI state before acting. Revalidate changed heads or bases.
Check unresolved writes against the
[retry rules](../../skills/dependabot-pr-maintenance/SKILL.md#retrying-github-writes).
Follow the invoking prompt through its original completion checks, keeping
the record current.

Keep unchanged pending checks quiet. After the first scheduled pending turn,
check run or notification evidence for quiet behavior and report any gap in
verification. If continuation depends on owner activity, distinguish owner
messages in this chat from scheduled triggers and agent relays.

At completion, deadline, retry limit or another stop condition in the prompt,
including when only owner decisions remain, retire the recorded temporary
heartbeat with the automation tool. Close the record, compare the original
snapshots and clean up disposable resources when no longer needed. A later
trigger for a closed run only retires its temporary heartbeat. Report the
outcome, failures or required owner action once.

### Combined weekly runs

When both weekly prompts are invoked, share one continuation record and at
most one temporary heartbeat. Keep the deadline set by the run's first wait
across both phases. Preserve each phase's scope and authority.
Record unstarted phases as remaining work. Serialize writes to the same
repository and refresh its base between phases. Check each phase's own
completion criteria before closing the combined run.

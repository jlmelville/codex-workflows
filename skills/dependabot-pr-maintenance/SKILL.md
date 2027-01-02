---
name: dependabot-pr-maintenance
description: Review, validate, update, or merge Dependabot and Renovate PRs. Use for dependency updates, GitHub Actions SHA pins, stale bot branches or checks, temporary merge-result validation, lockfile or comment fixes, batch merges, and expected-head safety.
---

# Dependabot PR Maintenance

Use this for automated dependency update pull requests.

## Authority

- For review requests, inspect, validate, and report without changing the PR
  branch or merging.
- Update a bot branch or merge only when the user explicitly requests it or an
  explicit repository instruction authorizes autonomous dependency-PR updates
  or merges. Do not infer authority from CI configuration, auto-merge settings,
  branch settings, or prior behavior.

## Triage

1. Confirm the PR author is the dependency bot and the target repository is
   correct.
2. Inspect the title, dependency name, old version, new version, update type,
   changed files, and PR body.
3. Read the exact patch. Do not rely only on the PR title.
4. Identify whether the update is patch, minor, major, security, or tooling
   metadata.
5. Resolve the PR's base branch from its metadata. Check whether its head is behind the current
   remote base and whether the displayed diff represents the true merge result.
6. Across multiple repositories, serialize GitHub PR search and list requests or
   use explicitly bounded concurrency. Treat a connector secondary-rate-limit
   response as a retryable API condition, not evidence that the repository is
   inaccessible; continue discovery with serialized `gh pr list` requests.

## Conditional Workflows

- For Renovate Dependency Dashboard, compatibility-island, or configuration
  work, read [renovate.md](references/renovate.md).
- For SHA-pinned GitHub Actions updates, stale red checks, patch-based combined
  validation, or batch merges, read
  [pinned-actions-and-stale-ci.md](references/pinned-actions-and-stale-ci.md).
- For filesystem checkout discovery and checkout-preservation evidence, use
  `${HOME}/.agents/skills/dependabot-pr-maintenance/scripts/checkout-state.py`
  `discover ROOT...`. Discovery errors mean an incomplete inventory. Check rejected
  markers. Before inspecting an existing checkout, save a private `snapshot` outside
  that checkout, use `inspect CHECKOUT VIEW`, then `compare` against the snapshot.
  See `--help` and `inspect --help`. Keep raw Git output private.

## Safety Checks

- For GitHub Actions, check the full SHA against the advertised upstream tag.
  Check the tag on the same `uses:` line even when the bot changed the SHA.
- For lockfiles, confirm dependency graph changes match the PR description.
- For major updates, check runtime requirements and breaking changes before
  merging.
- For security updates, prioritize validation but still inspect the patch.
- For generated bot branches that predate recent base-branch changes, preview or test
  the merge result before merging.
- If the local worktree is dirty or on unrelated work, validate patches in a
  temporary clone or worktree under `/tmp` instead of touching user changes.

## Validation

Use GitHub check status first, then run local checks when the repository is
available locally:

```sh
gh pr checks <number> --repo owner/repo
gh pr diff <number> --repo owner/repo --patch
```

If sandbox DNS or network restrictions block a read, retry it with approved
network access scoped to the command. This alone says nothing about the PR
or authentication.

For scripted `gh pr view --json` checks, prefer portable fields:
`state`, `mergedAt`, `mergeCommit`, `headRefOid`, `mergeable`, and
`mergeStateStatus`. Avoid relying on a `merged` field; older `gh` versions may
not expose it.

After a branch update, compare the fetched commit with the PR's current
`headRefOid` before reviewing the diff or running local checks. The pull ref can
lag behind. If it differs, fetch the named branch from the PR's head repository
and confirm the commit matches the refreshed PR head before using it.

## Retrying GitHub writes

After an interruption or lost response, check whether the requested change
is pending or complete. For a CI rerun, compare the run ID, attempt number
and status with the pre-request state. An unchanged read can be stale.
If the change is visible, follow it through validation without resubmitting.

Any retry must still be authorized and within the original limits. Repeat
the request only if you know prior attempts could not take effect (for
example, dispatch was blocked) or repetition cannot duplicate the effect.
Otherwise keep checking within those limits and report any unresolved outcome.

## Updating The PR

Keep corrections on the PR branch specific to the update. For a tagged action,
put the verified release beside the updated SHA as `# v1.2.3`. Remove any
superseded standalone label so Dependabot can maintain the inline version.

For a stale or conflicting branch, use only recovery methods authorized for this task.
Prefer a branch update or bot regeneration unless a narrow manual fix is safer.
Ask the bot to rebase or recreate a PR only when the request and its delivery method
(such as a PR comment) are authorized. If no permitted method resolves the conflict,
report the PR as pending and continue independent work. Never rewrite broad bot changes by hand.

## Merge

1. Immediately before each merge attempt, re-read the PR head SHA, base branch and current
   remote base SHA, mergeability, checks and whether the PR has already merged.
2. Compare both commits with the validated pair. Restart validation for a changed head.
   If the base moved, reassess the merge result and repeat affected checks against the new base.
3. Merge only when required checks pass, or when failed checks have been
   classified and explicitly accepted by the user or repository instructions.
4. Use an expected head SHA so the merge fails if the branch moves, for example:

   ```sh
   gh pr merge <number> --repo owner/repo --squash --match-head-commit <sha>
   ```

   Add `--delete-branch` when the user or an explicit repository instruction
   requests branch deletion. Use `--merge` or `--rebase` only when that matches
   repository convention.
5. After a connection error, [check the write outcome](#retrying-github-writes).
   An open PR can have a queued merge. Repeat all pre-merge checks before
   any permitted retry with approved network access.
6. Confirm the PR is merged, record the merge commit or resulting commit SHA,
   and verify branch deletion when requested.
7. Fetch the remote base branch after merging without disturbing local changes.
   Avoid `git pull` or checkout changes when the worktree is dirty.

## Report

Summarize the dependency, version change, files changed, checks observed, merge
commit, and any local follow-up. Mention if CLI authentication or network
approval affected inspection.

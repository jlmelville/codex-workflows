# Pinned Actions And Stale CI

Use this reference for GitHub Actions dependency PRs, stale failures, combined
patch validation, and batch merges.

## Pinned Actions PR Audit

For GitHub Actions PRs that update SHA-pinned `uses:` entries:

1. Confirm bot author, patch scope, and changed workflows or composite actions.
2. Verify each updated ref remains a full-length SHA. Flag missing, stale
   or separate-line version labels on tagged actions.
3. Check each new SHA against the advertised upstream tag or tags with
   `git ls-remote`.
4. Compare the PR base with the current remote base branch; validate the state
   that would actually be merged, not only the displayed PR diff.
5. Apply the PR patch to a clean temporary checkout when the local worktree is
   dirty or the PR branch is stale.
6. Run the workflow audit and check changed composite actions on the patched or merged state.
7. For a batch of narrow action-update PRs, test each PR individually and then
   test the combined merge result in `/tmp` before recommending merge order.
8. Report a merge-safety summary that separates patch safety, stale CI state,
   missing network/tool validation, and local dirty-worktree constraints.

If `git worktree add` fails because the repository cannot write administrative
metadata beneath `.git/worktrees`, switch immediately to a standalone temporary
clone under `/tmp`. Fetch or apply the already-reviewed PR changes there, test
each patch and the combined merge result, and leave the original checkout
untouched.

If a clean checkout cannot fetch PR refs because inherited Git URL rewriting or
local SSH configuration routes the remote through an unusable transport,
materialize each already-reviewed patch with `gh pr diff <number> --patch` and
apply the patches sequentially with `git apply --3way`. Confirm every patch
applies cleanly, the combined diff contains every expected pin, and the final
state passes the workflow validators. Writing patch files with shell
redirection may require separate network approval when the redirection prevents
an existing `gh pr diff` prefix rule from matching.

Run the complete [workflow audit](../../github-actions-hardening/SKILL.md#checks).
It skips composite action metadata. For each changed composite action, set `action_file` to
its `action.yml` or `action.yaml` path and check the file directly.

```sh
"${HOME}/.agents/skills/github-actions-hardening/scripts/check-action-tag-comments.sh" \
  --quiet --require-sha --require-inline-tag "${action_file:?set the composite action path}"
```

For files containing intentionally untagged pins, replace `--require-inline-tag` with
`--require-comment` and check the reasons and tagged releases' inline labels manually.
Keep the upstream SHA check for each tagged update.

If checks are still running, wait for completion before merging.

## Failed Check Triage

For a red check on a narrow bot PR:

1. Inspect the failing log enough to identify the file, line, command, and
   failure class.
2. If a third-party check links to a JavaScript-only page that does not expose
   its log, use the service's public read-only build or job API to resolve the
   current job and retrieve its raw log. Confirm the job belongs to the current
   commit before relying on a bounded diagnostic from it.
3. Trace the failure through changed dependencies and actions, including failures in untouched code.
   An unchanged failure location alone does not establish that the failure is unrelated.
4. Compare against the current remote PR base branch resolved from PR metadata; stale bot bases can
   fail on code already fixed there. Reproduce on that base when needed to establish attribution.
5. When the original failure is established as stale, the PR merges cleanly into its current remote
   base, and the merged state passes relevant checks, recommend rebase, rerun, or merge according to
   repository policy.
6. Do not change unrelated product or language code on a dependency bot branch
   merely to make a stale-base check green.

When the failure is confined to an external setup or resolver service, probe
the same operation after the service appears to recover. If it succeeds and
reruns are authorized, limit the retry to the failed jobs.

```sh
gh run rerun RUN_ID --failed
```

Wait for the refreshed run, then follow the [merge checks](../SKILL.md#merge)
for the current head and base. If the rerun first fails only because the
GitHub API is blocked by the sandbox, use the existing narrowly scoped network
approval retry rather than reclassifying the CI failure.

Separate conclusions clearly:

- `unsafe patch`: the dependency update changes risky behavior or fails on the
  merged state.
- `stale CI failure`: the bot branch failed because its base or check run was
  old, while the patch and current merge result are acceptable.
- `infrastructure CI failure`: the current third-party job failed because of a
  runner or service condition such as clock skew, an outage, or a broken image
  that is demonstrably unrelated to the patch. Corroborate this with the raw
  log and current-base or recent-build history; passing maintained CI alone is
  not sufficient evidence.
- `inconclusive`: validation could not inspect logs, fetch upstream refs, or
  run the relevant checks.

For a retired CI provider, distinguish historical PR-head statuses from a fresh
context emitted for the current commit. Only the latter shows that provider
triggers remain active.

## Batch Merge

When merging multiple bot PRs, especially overlapping Dependabot action PRs,
follow the core [Merge loop](../SKILL.md#merge) for each PR, completing its
confirmation and fetch steps before moving to the next. Apply these additional
batch checks and recovery steps:

1. Reconfirm the bot author and target repository for each PR.
2. If mergeability is `UNKNOWN`, wait briefly and re-read. GitHub may report
   `UNKNOWN` immediately after a preceding merge while it recomputes the next
   PR's merge result.
   If a connector reports only a normalized boolean, fetch raw PR `mergeable`
   and `mergeable_state` fields before interpreting `false` as a conflict.
   Raw `mergeable: null` is still pending; raw `false` is non-mergeable.
   Keep unresolved state pending and retain the expected-head and required-check
   gates before merging.
3. For the PR just merged, treat direct
   `gh pr view <number> --json state,mergedAt,mergeCommit` as the source of
   truth. If `gh pr list --state open` still shows it, wait and re-read before
   retrying the merge or reporting an inconsistency.
4. After each merge and fetch, re-read the remaining PRs because mergeability
   and checks may have changed.
5. If logically compatible dependency-only edits conflict textually, resolve
   the intended combined versions only in the disposable validation checkout
   and run the combined checks there. Do not push that temporary resolution to
   a bot branch.
6. Merge one verified PR and follow [authorized recovery](../SKILL.md#updating-the-pr)
   for each remaining conflict. For every regenerated head, re-read the exact patch and
   PR state, repeat relevant local validation, wait for fresh required checks and use the
   new expected head SHA when merging.
7. After the last merge, treat the final base-branch commit as the terminal
   batch witness. Wait for every supported workflow on that commit to reach a
   terminal state and record the result. Concurrency-cancelled intermediate
   pushes are acceptable when the final supported run succeeds; a fresh
   legacy-provider context on the final commit is not.

If inherited global Git URL rewriting sends the post-merge fetch through an
unusable transport, bypass global configuration for that fetch and use an
explicit HTTPS URL and refspec:

```sh
GIT_CONFIG_GLOBAL=/dev/null git -C <repo> fetch \
  https://github.com/<owner>/<repo>.git \
  <branch>:refs/remotes/origin/<branch>
```

This updates the remote-tracking ref without changing the checkout or the
configured remote. Bypassing global configuration also bypasses global
credential helpers, so use this form directly only for public repositories or
with separately configured authentication.

# R CI dependency maintenance

Run this task now. Load saved settings from
`${XDG_CONFIG_HOME:-$HOME/.config}/codex-workflows/weekly-r-ci-updates.yaml`
when present, then apply overrides supplied by the invoking message or local
entry point. Overrides apply only to this run unless the user asks to save them.

Require `github_host`, `github_account`, `repository_owners`, `checkout_roots`,
and `mode` (`review` or `merge`). On first use, inspect available CLI account
metadata and user-supplied context, including any existing local entry point.
Suggest settings from that evidence and ask one concise question covering only
unresolved choices. Default to `review` when mode is unspecified. Repository
owners and merge authority must come from user instructions or saved settings;
do not infer them from the authenticated account. Confirm inferred owners and
any proposed merge mode before using them.

On first use, save only settings approved for future runs as YAML at the path above,
outside Git worktrees. Keep one-time overrides out of those defaults. Save `mode: review`
unless the user explicitly approves `merge` for future runs. Preserve the approved
repository limits when saving defaults. If the user has only authorized this run,
leave settings unsaved. Never save credentials. If saving is blocked, report it
and continue with the resolved settings.

Optional `repositories` is a nonempty list of exact `owner/name` identities on
`github_host`; each owner must appear in `repository_owners`. Ask for correction
before discovery if the list is empty, malformed, or outside those owners.
Omitting this setting retains owner-wide discovery.

Find qualifying GitHub Actions dependency updates in R package repositories
within that scope. Review mode validates and reports without changing GitHub
state. Merge mode also performs the authorized updates and merges below. Leave
blocked items for follow-up and continue with independent repositories.

For local Air/lintr upgrades and matching CI pins, invoke the separate
[R tooling prompt](weekly-r-tooling-updates.md) with its own settings and authority.
It can share a weekly run with this prompt; Dependabot merge mode alone does not
authorize its changes.

## Skills and authority

Apply `$dependabot-pr-maintenance`, including its pinned-actions, stale-CI, and
batch-merge guidance, plus `$github-actions-hardening` and `$r-ci-hardening`.
Use their current validation procedures and canonical audit scripts. Read
applicable repository instructions from existing checkouts and the fresh remote
default-branch tree before validation or edits.

In merge mode, this invocation authorizes merging qualifying PRs, justified CI
reruns, stale bot branch updates through GitHub's branch-update operation, and
small fixes directly needed for an update, such as putting the verified tag
inline with an updated SHA. Work through the batch without asking for confirmation on each PR.
Revalidate any changed PR head. Neither mode authorizes comments or reviews,
force-pushes, branch deletion, protection bypasses, or unrelated changes.

## Prepare for discovery

[Verify GitHub access](procedures/github.md#verify-access) with `github_host`
and `github_account`. Follow [checkout preservation](procedures/github.md#preserve-local-work)
for existing checkouts. Start validation and authorized changes in disposable
clones at the current remote default-branch commit.

## Discover the batch

- Use `checkout-state.py discover ROOT...` from the installed maintenance skill for
  filesystem candidates beneath `checkout_roots`; inspect rejected markers and
  report incomplete inventories. Resolve candidates' GitHub identities from
  remotes and deduplicate by host and `owner/name`.
  Maintain only repositories on `github_host` whose owners appear in
  `repository_owners` and, when supplied, whose identities appear in
  `repositories`.
- Include repositories without local checkouts. When `repositories` is
  supplied, query each listed repository directly instead of listing all
  repositories for its owner. Otherwise discover repositories for every
  configured owner on GitHub. Skip archived repositories. Confirm R package
  identity using the root `DESCRIPTION` on the current remote default branch;
  GitHub's primary-language label can miss packages with substantial C++ code.
- Paginate repository and open-PR listings. Serialize GitHub listing/search
  requests and follow the skill's rate-limit and network retry guidance. Record
  discovery failures instead of treating them as empty results.
- Eligible PRs are genuine Dependabot updates targeting the repository's
  current default branch and consisting solely of GitHub Actions dependency
  version/SHA changes in workflows or composite actions, with associated
  version comments. Exclude drafts, runtime/package dependency updates, source
  changes, and broad workflow redesigns. Major action updates can qualify after
  checking upstream release notes, migration requirements, and runner/runtime
  compatibility.

## Validate and merge

Follow the skills' candidate review and validation loop, including individual
and combined merge-result validation against the latest remote default branch.
Use hosted R package checks; add local package validation when repository
instructions or the particular change require it. Review mode reports the
existing check results and any evidence that would require a remote change.

In merge mode, follow the skills' stale-check recovery and sequential merge
loop, including expected-head protection and reassessment after each merge.
Repeat affected validation when a PR head or base moves. Keep fixes confined to
the CI update. Unrelated failures do not authorize ignoring required checks.

Process independent repositories while checks run, then revisit pending
candidates. Bound retries and report unresolved blockers. After the last merge
in each repository, verify workflows on the final default-branch commit as
required by the batch skill and report any post-merge failure explicitly.

## Continue across CI waits

Bound waiting to two hours from the first wait. Follow the
[continuation procedure](procedures/github.md#continue-across-waits)
for pending PR and post-merge CI. Track the resolved mode and merge commits
in any continuation record. When the R tooling prompt is also invoked, use
the [combined weekly procedure](procedures/github.md#combined-weekly-runs).

## Report

Summarize discovery coverage, including repositories with no eligible updates
and any gaps. When `repositories` is supplied, account for every listed
repository, including access failures and exclusions. Give a compact table of
PR links, dependency changes, outcome, validation results, and merge commit or
concrete blocker. In review mode,
identify candidates ready to merge without claiming they were merged.
Distinguish merged, blocked, pending, and out-of-scope items. Confirm local
checkouts were preserved and identify follow-up work. If a continuation was
needed, report the continuation method, actual resumptions, retries, temporary heartbeat
removal when used, and any observed user reminders, approvals, or troubleshooting.

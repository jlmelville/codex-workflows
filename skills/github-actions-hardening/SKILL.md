---
name: github-actions-hardening
description: Configure or audit GitHub Actions security and validation, including action pins, credentials, permissions, and Dependabot configuration.
---

# GitHub Actions Hardening

Use this for shared GitHub Actions policy and audit tooling. Combine it with a
more specific language or package skill when one applies.

## Use A More Specific Skill When

- For workflows in R package repositories, also apply `$r-ci-hardening` as the
  R-specific overlay on the shared rules and audit tooling here.
- Use `$dependabot-pr-maintenance` for automated dependency PR review or merge
  decisions.
- Use `$repo-bootstrap` when creating first-pass CI for a new repository.

## Workflow Rules

1. Pin third-party `uses:` entries to full-length commit SHAs.
2. Put the verified release tag on the same line as the SHA, e.g.
   `uses: actions/checkout@<full-sha> # v7.0.1`. [Dependabot updates inline tags](https://docs.github.com/en/code-security/reference/supply-chain-security/supported-ecosystems-and-repositories#github-actions).
   Prefer the exact release to a moving major tag. For an untagged commit,
   give a short reason instead of guessing a version.
3. Set top-level permissions to read-only unless the workflow requires more:

```yaml
permissions:
  contents: read
```

4. Put write permissions only on the narrow job that publishes, deploys, or
   comments.
5. Set `persist-credentials: false` on every `actions/checkout` step unless a
   later step intentionally uses the checkout token.
6. Use concurrency for expensive workflows and deploy workflows.
7. Keep pull request workflows build-only; do not deploy or publish from
   untrusted PR code.
8. Keep Dependabot configured for `github-actions`.
9. For privileged triggers such as `issue_comment`, `pull_request_target`, or
   `workflow_run`, treat PR heads and their artifacts as untrusted. Do not
   execute them with secrets, write permissions, or persisted credentials. If a
   trusted same-repository branch must be updated, verify its provenance, bind
   analysis to the approved immutable head SHA, and use a separate privileged
   write-back job with an expected-head guard.

## Review Procedure

1. Inspect the workflow diff and any generated scaffolding before editing.
2. Check each external `uses:` line for a full SHA and a matching inline tag.
   When updating a pin, replace any standalone version or boilerplate pin comment.
3. Confirm job and top-level `permissions` are as narrow as practical.
4. Confirm checkout credential handling is per-step, not just somewhere in the
   file.
5. Check fork and same-repository PRs separately. Confirm neither can write
   to protected branches, publish releases, or deploy sites. Trace job and step
   conditions to verify that jobs running PR code never receive reusable upload
   credentials, even in later steps. A clean lint run cannot establish this.
6. For privileged events acting on a PR, trace the checked-out revision, code
   execution, credentials, artifacts, and write-back boundary as one path.
7. Run the checks below.

## CI Test Selection

When adding a regression or claiming CI coverage, trace the production behavior
through its test, the exact runner command and configuration, required dependencies,
job conditions, and workflow event/path filters. Check that changing the production file,
regression file, or required runner/configuration alone triggers the relevant workflow.
Confirm the intended test actually executes and reaches a terminal result; selection with a skip or
a green unrelated job does not establish coverage.

When a release check repeatedly fails because of defects in its own test machinery, simplify the
affected check while preserving the behavior it protects. Put deterministic regression coverage
locally where practical and retain hosted checks for behavior that depends on the hosted
environment.

## Checks

Use this skill's bundled audit script as the canonical workflow check. It runs
`actionlint`, `zizmor` with its supported fallback, and checks for full-SHA
action pins and comment presence. Zizmor checks credential persistence per
checkout step and receives sibling
`dependabot.yml` and `dependabot.yaml` files, including when workflows are absent.
It uses strict collection so malformed configuration fails the audit; scanner
versions must support Dependabot collection and `--strict-collection`.
When a pinned composite action performs or may perform checkout, inspect its
pinned source or use an explicit checkout before claiming the credential boundary is satisfied.

```sh
${HOME}/.agents/skills/github-actions-hardening/scripts/audit-actions.sh --quiet .github/workflows
```

From this source repository root, the same script is under:

```sh
./skills/github-actions-hardening/scripts/audit-actions.sh --quiet .github/workflows
```

Run ShellCheck separately for repository shell scripts when applicable:

```sh
shellcheck path/to/scripts/*.sh
```

The offline audit accepts legacy comments above a pin and reasons for untagged
commits. Use `--require-inline-tag` to check placement for tagged releases.
Add `--verify-remote` to compare tags with SHAs using `git ls-remote`, which
may need network approval.

```sh
${HOME}/.agents/skills/github-actions-hardening/scripts/check-action-tag-comments.sh --quiet --require-inline-tag .github/workflows
${HOME}/.agents/skills/github-actions-hardening/scripts/check-action-tag-comments.sh --quiet --require-inline-tag --verify-remote .github/workflows
```

The tag-comment checker accepts a single workflow or composite action metadata file
(`.yml` or `.yaml`). Use a file target when a new workflow must remain isolated and untracked.
Ordinary `git diff --check` ignores untracked files. Inspect
`git diff --no-index --check /dev/null <workflow-file>` as a focused whitespace
check. A silent exit status of 1 is expected when the file differs from
`/dev/null`; reported whitespace errors are the failure signal.

Treat tool failures from network or missing dependencies separately from
workflow findings, and rerun after installing or approving the needed tool.
Prefer an installed `zizmor` when present; use `uvx --quiet --no-progress zizmor` as the fallback.

## CI Triage Fallback

If a job was cancelled before any step ran, inspect its check-run annotations for that attempt.
They can explain a failure to acquire a runner when the job list shows only cancellation.
Report a confirmed scheduling failure as infrastructure trouble and the tests as unrun.

When `gh auth status` reports invalid credentials in a network-restricted Codex
environment, first confirm that the expected CLI configuration is present and
that no environment-token override is intentionally active. Rerun the same
read-only status check through the narrow network-approval path before
concluding that GitHub rejected the credential. Request reauthentication only
after that networked check fails.

When authenticated access is genuinely unavailable but the repository is
public, use public Actions run/job metadata and public job-page annotations as
a fallback. Be explicit that authenticated raw logs may remain unavailable; do
not claim certainty beyond the visible annotations and status metadata.

## Dependabot

Use a minimal Dependabot configuration for GitHub Actions unless the repository
already has stricter conventions:

```yaml
version: 2
updates:
  - package-ecosystem: github-actions
    directory: /
    schedule:
      interval: weekly
    cooldown:
      default-days: 7
```

The cooldown delays version updates until a release is at least seven days old.

Review Dependabot PRs with `$dependabot-pr-maintenance`.

## Merge Safety

For action update PRs, resolve the PR's base branch from its metadata and inspect the merge result
against that current remote base. A direct comparison of a stale head with the base can appear to
remove newer workflow hardening even when the actual merge is clean.

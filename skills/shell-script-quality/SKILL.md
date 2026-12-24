---
name: shell-script-quality
description: Review, write, and harden shell scripts and shell-heavy automation. Use for .sh files, install scripts, CI snippets, portability, quoting, error handling, command availability, output behavior, ShellCheck, and safe filesystem operations.
---

# Shell Script Quality

Use this for shell scripts and shell-heavy CI snippets.

## Script Contract

Start by identifying:

- supported shell (`bash`, POSIX `sh`, or another shell),
- expected working directory,
- required tools,
- inputs and arguments,
- normal, quiet, verbose, and failure output,
- files or directories the script may create, overwrite, or delete,
- intended failure behavior.

Use `#!/usr/bin/env bash` only for Bash scripts. Do not use Bash-only features
in scripts that claim POSIX `sh` compatibility.

## Bash Defaults

For Bash automation, prefer:

```sh
set -euo pipefail
```

Then handle expected nonzero commands explicitly with `if`, `case`, or `|| true`
where silence is intentional. Avoid letting `set -e` obscure a meaningful
failure message.

For a consequential producer, check failure explicitly before consuming its
output. A loop reading process substitution does not inherit the producer's
status, even with `pipefail`; capture discovery into a checked temporary file
(preserving NUL delimiters for filenames) before looping. Distinguish a search's
no-match status from operational failure rather than masking both with `|| true`.
Separating command substitution into an assignment helps expose its status, but
`set -e` can still be disabled by the caller's conditional context. Exercise the
complete command with an injected producer failure, not just the helper alone.

In a `while read` loop, a child reading standard input can consume the remaining
entries and still exit successfully. Read the list on a separate file descriptor
or redirect the child's input from `/dev/null` when it needs no input.

## Output Behavior

Keep routine success silent or limited to one stable summary. Put machine
payloads on standard output and diagnostics on standard error. Add `--verbose`
when progress is useful, and `--quiet` when a frequently composed command has
normal output that callers may need to suppress.

When wrapping a noisy command, use its quiet and no-progress flags when failure
diagnostics remain complete. Otherwise capture its output, emit a compact
success summary, and replay the actionable output on failure. Never discard
warnings or errors merely to reduce output volume.

## Bash Portability

If a script may run under macOS `/bin/bash`, target Bash 3.2 unless the workflow
explicitly installs and invokes a newer Bash. Avoid Bash 4+ features such as
`mapfile`, `readarray`, `local -n`, and `declare -n`; use `while read` loops and
ordinary arrays instead.

When a repository promises an older Bash, run representative behavior checks
through the actual promised interpreter and verify that the script's normal
executable-resolution path selects it; a passing `env bash` run may only
exercise a newer package-manager shell. Under Bash 3.2 with `set -u`, branch on
an array's length before expanding `${array[@]}` when it can be empty, even
after assignment.

Bash 3.2 can continue past a false standalone `[[ ... ]]` even with `set -e`.
Make test assertions fail explicitly, for example
`[[ "$actual" == "$expected" ]] || exit 1`. Force a mismatch and check that
the test exits nonzero under the minimum shell.

## Robust Patterns

- Quote expansions unless word splitting is required.
- Use arrays for argument lists in Bash.
- Use `mktemp` for temporary files and clean them up with `trap` when needed.
- Treat `--dry-run` as a non-mutating contract: do not write to, lock, or stage
  beneath the destination, or require destination write access.
- Check required commands with `command -v` and fail clearly if they are
  mandatory.
- Validate arguments before doing work.
- Avoid shell special or tied parameter names for locals and loop variables. In
  zsh, lowercase `path` is tied to `PATH`, so assigning it rewrites command
  lookup; use task-specific names such as `header_file` or `candidate_file`.
- Prefer explicit paths and scoped deletes over broad globs.
- Avoid `eval` and command construction from untrusted input.
- Keep parsing simple; use a language with structured libraries when shell would
  become ad hoc parsing.

## Repository Integration

- Keep scripts executable when they are meant to be run directly.
- Include scripts in the repository's main validation command.
- Run ShellCheck in CI when the repository contains shell scripts.
- For GitHub Actions snippets, apply `$github-actions-hardening` too.

## Bounded Parallel Checks

Parallelize only a small, measured set of demonstrably independent checks when
plain shell job control materially reduces latency. Capture each job's output
separately, wait for every job while collecting all statuses, replay diagnostics
in a stable order, propagate failure, and clean up scoped temporary output.

When ShellCheck cannot see that an `EXIT` trap reaches its cleanup function,
use only the narrow documented `SC2317` or `SC2329` suppression required by the
supported versions after confirming the function has no other caller.

## Checks

Run:

```sh
bash -n path/to/script.sh
shellcheck path/to/script.sh
```

Also run representative behavior checks:

```sh
path/to/script.sh --help
path/to/script.sh expected-mode
path/to/script.sh invalid-mode
```

When output modes exist, assert default, quiet, verbose, and failure streams;
quiet success must not make failures silent.

For install or sync scripts, test against a temporary target when possible
before touching live directories. Exercise dry-run against an absent or
read-only target, and assert the destination remains absent or unchanged.

## Review Focus

Prioritize findings that can cause data loss, hidden failures, incorrect
success exits, bad quoting, unsafe deletes, broken CI behavior, or scripts that
depend on unavailable tools without a clear error.

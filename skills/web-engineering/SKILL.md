---
name: web-engineering
description: Implement, refactor or review JavaScript, TypeScript, HTML, CSS and Node.js features. Use for browser UI, embedded editors, web tooling and their tests or dependencies. Skip prose-only edits.
---

# Web Engineering

Start with the project's supported runtimes, build and check commands. Trace the
changed user action through state, rendering and any host or persistence boundary.
Identify an observable failure an otherwise plausible implementation could cause.
For review requests, report findings without modifying the project.

## Keep ownership clear

- Give each decision one owner. Separate stable data and transformations from
  DOM effects and privileged I/O. Share an implementation when consumers have
  the same contract. Check differences in lifecycle, deployment and failure
  handling before merging superficially similar code.
- For asynchronous work, identify which instance owns listeners, pending results
  and cleanup. A late response must not overwrite a newer draft or revive a
  closed view. Distinguish requested, acknowledged and durable state.
- Inspect the changed dependency paths. Use available measures of cycles,
  reachability, fan-out and branch complexity to locate concentrated decisions.
  Follow dynamic consumers and generated entry points before claiming dead code.
  Use [architecture-audit](../architecture-audit/SKILL.md) for a structural
  review when ownership is unclear or a change keeps spreading across modules.
  Avoid splitting functions just to meet a score.

## Choose the smallest adequate boundary

Compare platform capabilities, existing dependencies, a small local implementation
and a maintained package against the same behavior. Include supported browsers,
accessibility, the cost of getting a standard wrong and the transitive code shipped.
Prefer native controls with names, keyboard behavior and visible focus. Exercise
narrow layouts, zoom and focus after dynamic updates when affected.

For dependency changes, distinguish build access from runtime access. Inspect the
lockfile delta, provenance, licenses, lifecycle scripts and selected entry points.
Check advisories and registry integrity. For vendored code, reproduce the output
and notices from locked inputs with scripts disabled where possible. Verify the
installed artifact under its actual network policy. Keep maintainer tools out
of the shipped application.

Treat document content and host messages as separate inputs. Constrain message
senders, resource access and writes to the intended grant. When rendering supplied
markup, verify what can execute, navigate or load during parsing as well as after
display. Exercise containment in a browser when that boundary changes.

## Verify the change

- Choose the cheapest check that would fail for the identified mistake. Assert
  the result through a public interface. For a regression, reproduce it before
  the fix or demonstrate the check rejects a plausible wrong result.
- Use real browser interactions for layout, selection, focus and event ordering.
  Replace only unavailable boundaries. For a simulated host, exercise real files
  or protocol handlers where practical and name what still needs a host check.
- When state should survive a layout change, establish it through the user
  interaction, resize the same page and check what remains selected and visible
  before repeating the interaction.
- When users may repeat or correct a choice, exercise the next choice and check
  what context they must reconstruct.
- For a desktop editor trial, give the user a disposable example they can reach
  through the intended link or project tree. Open it the same way and check
  which viewer displays the file. If only the user can try that route, leave
  viewer selection unverified.
- Run the project's relevant format, lint, standards and behavior checks. Verify
  that changed source is included, especially inline scripts, styles and generated
  bundles. When adding checks, give local runs and CI the same entry point and
  exercise it in a clean checkout. Report skipped checks and untested platforms.

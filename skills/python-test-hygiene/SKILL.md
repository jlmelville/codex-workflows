---
name: python-test-hygiene
description: Design or review pytest coverage for Python research software, numerical kernels, cached experiments and visualizations. Use for regression tests, changes to statistical results, validation before refactoring, or checking if tests can catch plausible wrong answers.
---

# Python Test Hygiene

Start with the claim a reader or downstream computation relies on. In a review, report
what the suite establishes and give a distinguishing example. When implementation is
requested, run that example against the original and revised behavior. Keep a passing
control for behavior that should survive. Group regressions by the bug they protect.

Prefer the shortest public path that observes the failure. Use a private kernel directly
when the wrapper hides an important intermediate quantity or reproducibility depends on
controlling the samples. Explain which invariant justifies the narrower test. Check the
actual configured test roots before interpreting a passing suite.

## Choose a discriminating example

- **Score or objective.** Write the sum on paper for a tiny asymmetric input. Identify
  the unit of observation, sampling law, direction, self and tie policy, denominator
  and order of nonlinear operations. Check identity and one known imperfection. Compare
  a vector result with its intended reduction. Vary the requested scale or sample
  count while holding the problem fixed. If requests should be independent, compare
  the same request alone and in a batch with one that needs different inputs.
  Derive the expected relation before comparing an estimate with an exhaustive calculation.
- **Arrays and tables.** Try unequal group sizes, reordered rows with remapped indices,
  nonconsecutive category codes, duplicate rows and repeated table indices where relevant.
  Ask which operations align by label and which align by position. Check output shape,
  paired indices and values together. Separate a missing result from a measured zero.
- **Numerics.** Use an independent direct expression, a conservation property or
  a limiting case. Include a finite input near a numerical failure. State the scale
  for tolerances. Compare invariant distances or subspaces for nonunique solutions.
  For stochastic comparisons share the actual sampled objects when feasible. Keep
  accuracy, elapsed time, compilation and cache state separate in performance claims.
- **State.** Run twice with the same caller-owned objects, then change just one
  meaningful input. Compare cold, warm and reopened results. If work can resume,
  run a step that consumes the restored inputs and compare with a fresh run.
  For relocation, read the data from an isolated copy without access to the
  old path. Use a temporary home with a sentinel sibling for overwrite, cleanup
  or recovery tests. Exercise aliasing, missing inputs and a failing call.
  Check what survived before retrying.
- **Charts.** Verify point coordinates, color mapping and axis units using the
  returned figure. Invoke a supported interaction with a real row identifier and check
  what the user sees, such as the values in a tooltip. When drawing on caller-supplied
  axes, check that panels sharing an axis retain their intended ticks and limits.
  Confirm rendering leaves the caller's data unchanged, including when a callback raises.

Select the cases that separate plausible implementations. Avoid exhaustive products of
options. A regression can be one small array and one equality. When retiring tests,
identify which surviving assertion catches the old failure. Report the focused result,
the scope of broader checks, and any environment or data requirements left untested.

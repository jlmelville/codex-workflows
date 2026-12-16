---
name: python-architecture-audit
description: Audit Python project boundaries, modularity and simplification opportunities in packages, notebook-driven projects and multi-environment plugins. Use for structural reviews and before deleting or consolidating Python code.
---

# Python Architecture Audit

Use the [shared architecture audit](../architecture-audit/SKILL.md) for scope, authority,
consumer evidence and reporting. If routed from there, continue with that contract.
Select a typical consumer operation and a second operation that exercises a different
boundary, such as reopening saved work or running with only the core environment.

## Follow the Python entry points

- Resolve package roots from the build configuration. Include explicit re-exports,
  command entry points, string-selected factories, registered plugins and supported
  notebook calls. Inspect notebook source through
  [notebook inspection](../notebook-inspection/SKILL.md). Classify historical examples
  separately from current promises.
- Separate imports at module initialization from deferred and type-only imports.
  An apparent cycle can protect optional dependencies. In a clean interpreter check
  what importing the public entry point actually loads and which files it expects.
  Inspect subprocess commands before running them. A launcher can resolve packages,
  fetch data or initialize hardware on what appears to be a read.
- Follow one nondefault option from construction through normalization, dispatch and
  the operation it should change. Trace it back through returned values, saved data
  and display labels. Check where defaults bind, which object owns nested mappings
  and arrays, and what happens to the same caller on a second invocation.
- For multi-environment projects, distinguish interpreter and binary constraints
  from protocol differences. Compare the same small request and response across
  implementations before proposing shared code. Preserve the ability to use a light
  core independently and honor an explicit backend choice.

## Decide what to simplify

Identify the smallest place that can own a duplicated decision. Compare removing
the branch, moving it to that owner, or retaining it with a focused test. Prefer a
local function to new infrastructure when the variants share one real contract.
Where wrappers or separate environments solve a real compatibility problem, say
which dependency or consumer justifies the boundary. Check the oldest affected
interpreter before recommending a newer standard library feature.

Use [Python test hygiene](../python-test-hygiene/SKILL.md) for the behavior that
must survive and [the uv project workflow](../python-uv-project-workflow/SKILL.md)
for implementation in uv-managed projects. Give the evidence that would change
a conditional recommendation, including any unobserved plugin or notebook route.

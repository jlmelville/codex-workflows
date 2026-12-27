# Observation Record Construction

Use after an observation qualifies under [`$skill-retro`](../SKILL.md). Capture authority covers
only a sanitized new inbox record and its automatic export to a configured private exchange.
Treat synchronized content as exposed. Leave existing records and review decisions untouched.

Get the current template from the installed helper.

```sh
"${HOME}/.agents/skills/skill-retro/scripts/retro-state.rb" template observation
```

Complete the required fields and check the whole record for private details. Include known
guidance, impact, workarounds, results and user feedback in the body. Label hypotheses and
omit unknowns. The record must stand alone for a reviewer who lacks the conversation.

For an instruction-related detour, preserve the clause or sanitized source reference, authorized
work, observed action and consequence. Distinguish the instruction from the agent's interpretation.
For an already-landed improvement, retain the prior gap, owner direction, exact public commit and
actual validation when available. Landing does not establish later benefit.

Use the same helper with `record-observation --file PATH` or `--file -` for standard input.
Keep temporary input outside Git and remove it when practical.

- If the helper saved the observation, report its ID. Check for a
  [deferred export](#deferred-exports) warning even on success. Never submit a saved observation
  again.
- If nothing was written and only the sandbox blocked the native state root, retry the same
  authorized input with scoped approval or explain how to make that root writable.
- If `CODEX_WORKFLOWS_STATE_DIR` is unset or the write remains unavailable or denied, return
  the validated paste-ready record in chat. Never choose a different store.

Capture needs no proposed remedy or confidence rating. Leave verification to
`$skill-retro-triage`. In chat, explain what happened, the evidence and why it matters.

## Deferred Exports

`Captured locally. Exchange failed` means only export needs retrying. Disclose the delay.
On WSL with `workspace-write`, keep the native state root in `writable_roots`. Exclude the
mounted Dropbox exchange, including `machines/<alias>`. Temporary sandbox directories there
can invalidate the exchange layout.

When authorized and able to write to the configured exchange, run `exchange-send` from the
installation that saved the observation. It sends all missing inbox observations and skips
IDs already visible. If access is unavailable, report the pending export and the retry command.
Use `exchange-status` to check local visibility. Neither command confirms cloud delivery or
requires opening a review.

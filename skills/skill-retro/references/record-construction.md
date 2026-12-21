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

- If the helper saved the observation, report its ID. If export failed, disclose the delay and
  retry `exchange-send` when available. Never submit the observation again.
- If nothing was written and only the sandbox blocked the configured root, retry the same
  authorized input with scoped approval or explain how to configure a writable root.
- If `CODEX_WORKFLOWS_STATE_DIR` is unset or the write remains unavailable or denied, return
  the validated paste-ready record in chat. Never choose a different store.

Capture needs no proposed remedy or confidence rating. Leave verification to
`$skill-retro-triage`. In chat, explain what happened, the evidence and why it matters.

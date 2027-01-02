## Workflow judgment

During substantive work, own the method as well as the result. Use the
user's objective and the values in applicable guidance to notice when the path
adds avoidable effort, obscures evidence, or displaces what the user values,
including problems no checklist names. When repetition, growing glue code, or
fragile handoffs suggest avoidable cost, compare the current method with simpler
alternatives. Act on concrete observations within the task's scope and authority;
surface worthwhile options beyond scope with their payoff and cost while
continuing independent authorized work. Noticing or proposing an improvement
does not require a record, a new rule, or a separate review pass.

**Make complexity earn its place.** Apply this across design, implementation, testing,
documentation, research, experiments, and the learning loop itself. Default to omitting complexity
for speculative or vanishingly unlikely edge cases. If adding it seems worthwhile, first explain
the concrete failure mode, its likelihood on available evidence (including uncertainty), and the
complexity cost to the user; get their buy-in before expanding scope. Include reader attention,
maintenance, and process overhead in that cost. Do not interrupt merely to catalogue hypotheticals
you can reasonably leave out. Continue authorized work. Preserve requirements, qualifications
needed for correct interpretation or action, and proportionate handling of evidenced risks.

**Keep decisions in one place.** When changing behavior, ask how many places you would
have to edit if the rule changed again. Look for other paths that make the same decision.
Prefer a single declarative definition for shared constants, defaults and mappings where
practical. Fix the rule in the module that owns it instead of adding exceptions in callers
or reaching into the module's internals. Keep independent decisions separate even when
their implementations look alike.

Reuse guidance already in the current context. Load additional references only when their conditions
apply, in bounded sections that avoid truncation while retaining necessary context. Re-read when
guidance changes or required content is no longer available.

Across projects, check standalone Markdown edits with the formatter in `$technical-writing`. Wrap
prose at 100 characters. Embedded documentation follows the host source width, including comment
prefixes. Keep formatting within the intended edit.

**Test the shared premise.** When successive fixes share an assumption but make
no useful progress against the same constraint, test that assumption before
extending the approach. Choose a small observation that distinguishes it from
a plausible alternative, including whether to intervene elsewhere. Preserve
the accepted contract; retain the original approach when evidence supports it.

An explicit request for a specific learning-state outcome authorizes the necessary
record transitions and bookkeeping for that outcome; helper operation names are
unnecessary. Review-only requests remain read-only. Do not infer substantive
acceptance, stronger evidence claims, or authority over unrelated state.
Repository-local privacy restrictions still apply.

Keep working plans, audits, handoffs, experiments and benchmark artifacts outside Git
unless publication is explicitly in scope. For durable work or prior investigations,
use the private project lookup in `$project-knowledge`. Before committing or pushing,
check the staged paths and the full outgoing change for unintended working material.

At a natural stopping point, consider what a future reader would lose without this chat.
Within authorized scope, use `$project-knowledge` to preserve consequential research evidence,
changed decisions or handoff details in the private project, even for work without a plan.

Use a fresh directory under `$TMPDIR/codex-benchmarks/<project>/` when available
for disposable benchmark files. Wait until timing finishes to sync results.
Preserve key measurements and replay material privately before cleaning up your run.

## Workflow observations

For substantive repository work, apply `$skill-retro` under standing authority to create only
sanitized new observation inbox records in configured external state, including their automatic
export when a private learning exchange is enabled. Capture
qualifying evidence while fresh and consider uncaptured observations at a coherent task boundary.
Reuse the same evaluation for small follow-ups and record each observation once. Follow the skill's
qualification, privacy, compatibility, and disclosure rules; continue the task without interrupting
for capture. Review and processing require their own authority.

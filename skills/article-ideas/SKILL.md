---
name: article-ideas
description: Capture “this should be an article”, find and reconcile unfinished writing across machines, or regenerate the research and writing browser after a Frolic.
---

# Article Ideas

Use the private `ARTICLES.md` at the top of the shared knowledge folder.
Resolve it from any directory on Mac or in the WSL login shell.

```sh
python3 "${HOME}/.agents/skills/project-knowledge/scripts/project-path.py" --root
```

**Save an idea.** One sentence about the question, comparison or example
is enough. Use the conversation to resolve “this”. Leave venue, project and
priority open unless chosen. Look for the same question under another name
before adding it. Link related research where it helps. Leave open-ended
investigations in their [project records](../project-knowledge/references/records.md).

**Keep your place.** When work on a listed piece pauses or lands, update
its entry in place. Give the date, what exists, where to resume and the next
useful action or reason to wait. Point to the actual draft, branch and revision,
figure or study. Flag local-only changes. Keep a short pointer for work folded
into another piece, published or dropped so a later search can recognize it.

**Find unfinished work.** A status question is read-only. For a requested
search or refresh, compare the list with relevant project indexes, briefs,
ignored plans, notebook sources, working changes, branches, stashes and history
on this machine. Check later decisions and the current article before reviving
an old draft. Distinguish suggestions from commitments and supporting results
from written prose. Report what you could check and any gaps. Filing or
reconciling ideas alone authorizes no experiments, source edits or publication.

Keep the list outside Git. Use relative links within the knowledge folder and
repository-relative paths for local work. Let sync finish and use one writer
at a time. Preserve conflicting versions until reconciled. If the folder is
unavailable or the expected list is missing, report the gap and give the proposed
entry in chat. Never recreate a mount or silently start a second list.
After an edit, reread the entry and return a link to it.

## Browse research and writing

For an on-demand view, look for `writing/browser/README.md` under the resolved
knowledge root. Inspect the private generator and shared reader before running
them. Use the guide to rebuild locally from current records. For a new Frolic,
check the report's proposed study paths before including them. Distinguish
dated editorial choices from fresh observations. Report gaps and changed
evidence. If the generator is absent, offer a read-only summary from the records.

Return the local page or show its generated view in Codex as requested.
Keep editing and document previews in the relevant codex-plugins editor.
Browsing alone leaves the inventory, review, handoffs and research unchanged.

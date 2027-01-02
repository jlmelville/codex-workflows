# Codex Workflows

<!-- rumdl-disable MD013 -->
<!-- USER-AUTHORED PREAMBLE: Preserve verbatim unless James explicitly requests a change. -->
These are the last human words you are going to read on this repo. I am
experimenting with Codex skills and this is the repo for them. Apart from that,
I am just going to let Codex do its thing.
<!-- END USER-AUTHORED PREAMBLE -->
<!-- rumdl-enable MD013 -->

Personal Codex skills shared across machines, with an external learning loop
that lets agents improve those skills from experience. The aim is to keep the
human loop small without turning the public repository into an archive of
incidents.

## System Model

The system has four parts.

- **Source:** this Git repository contains the durable skills, prompts, and
  tooling shared between laptops.
- **Runtime and discovery:** `./install.sh` copies new or changed user skills into
  `$HOME/.agents/skills`, while tracked links under `.agents/skills` expose
  repository-only skills inside this checkout. These are the current `USER`
  and `REPO` locations documented by
  [OpenAI](https://learn.chatgpt.com/docs/build-skills#where-codex-loads-local-skills).
  The installer also maintains the canonical global learning block in the
  active Codex instruction file. It tracks its owned content and leaves
  unrelated installed skills and instructions alone.
- **Private resources:** optional [local settings and personal guides](#configure-private-resources)
  tell a skill where to find this computer's data and which examples to use.
- **Learning state:** `CODEX_WORKFLOWS_STATE_DIR` holds observations, legacy candidate
  reports, triage outcomes, and other working state outside the source
  repository and Codex home. It works locally by default. For multiple
  installations, see [Share learning through a synchronized folder](#share-learning-through-a-synchronized-folder).

The user runtime and learning state are replaceable. Git remains the source of
truth for reusable behavior and repository-local discovery links.

```text
project work -> observations -> review -> authorized improvements -> Git
                                                               |
                                                pull and install on each laptop
```

## Discover Capabilities

Generate the current human-facing skill catalogue from canonical skill
frontmatter and `agents/openai.yaml` metadata:

```sh
./scripts/list-skills.rb --catalog
```

The catalogue shows each capability, its activation contract, a copy-ready
invocation, and whether the skill includes scripts, references, or assets. It is
generated on demand so the README does not become a second skill inventory.

## Check Markdown wrapping

The [Markdown formatter](skills/technical-writing/references/markdown.md) checks both early and late
line breaks in standalone prose. It works across projects with Python 3 and uv. To add the same
check to GitHub Actions, use the [composite action](action.yml) after checkout.

```yaml
permissions:
  contents: read
jobs:
  markdown:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: jlmelville/codex-workflows@<full-commit-sha>
        with:
          files: |
            README.md
            AGENTS.md
```

Use a reviewed commit SHA and run the job on pushes and pull requests. List one file per line for a
gradual rollout. Omit `with` on the Markdown step to check all tracked Markdown.

## Steer With Principles

Use these names to redirect work when the cue fits. Follow the links for the
canonical guidance.

| Name | When to use it |
| --- | --- |
| [Make complexity earn its place](skills/skill-retro/assets/global-agents-learning.md#workflow-judgment) | Speculative edge cases start adding scope, caveats, tests, or process. |
| [Keep decisions in one place](skills/skill-retro/assets/global-agents-learning.md#workflow-judgment) | A fix in one caller could leave others following a different version of the same rule. |
| [Test the shared premise](skills/skill-retro/assets/global-agents-learning.md#workflow-judgment) | Successive fixes share an assumption but stop making useful progress. |
| [Evidence at the claim's boundary](skills/skill-retro/references/value-stream.md) | A check may establish less than the reported outcome. |
| [Simplify without weakening the contract](skills/architecture-audit/SKILL.md#judge-simplifications) | A proposed simplification may discard required behavior. |

## Set Up A Laptop

Install [rbenv](https://github.com/rbenv/rbenv#installation), ruby-build, and
the platform packages needed to compile Ruby first. The exact macOS and
Debian-like package lists are in
[Repository Maintenance](docs/repository-maintenance.md#repository-maintainer-tooling).

For Bash, load rbenv from the login profile that Codex can import. On the
Debian-like setup used here, with no `~/.bash_profile` or `~/.bash_login`, add
this to `~/.profile`:

```sh
if [ -x "$HOME/.rbenv/bin/rbenv" ]; then
    eval "$("$HOME/.rbenv/bin/rbenv" init - --no-rehash bash)"
elif command -v rbenv >/dev/null 2>&1; then
    eval "$(rbenv init - --no-rehash bash)"
fi
```

If Bash uses `~/.bash_profile` on another machine, put the block there or have
that file source `~/.profile`. Open a new login shell, then clone the repository,
install its exact Ruby, and install the managed skills:

```sh
git clone git@github.com:jlmelville/codex-workflows.git
cd codex-workflows
rbenv install -s "$(cat .ruby-version)"
./scripts/check-ruby-runtime.sh
./install.sh
```

The repository requires the exact CRuby version in `.ruby-version`; rbenv is
the supported user setup. Installed Ruby helpers pin that version through their
shebang even when they run from another repository with a different
`.ruby-version`, and reject any explicitly forced incompatible interpreter
before doing work. Bundler is needed only for repository development and
validation, not for running installed helpers.

[`skill-scopes.tsv`](skill-scopes.tsv) declares which skills belong in this checkout alone.
If a repository-local link is missing, restore it before installing. The installer checks
the links against the declared scopes.

1. Choose an external state directory and initialize it:

   ```sh
   export CODEX_WORKFLOWS_STATE_DIR=/absolute/path/to/codex-workflows-state
   ./skills/skill-retro/scripts/retro-state.rb init
   ```

   Keep it outside Git worktrees and Codex runtime directories. A reasonable
   local-only default is `$HOME/.local/share/codex-workflows`.

2. Make that location available and writable in every Codex session. Merge the
   following into `~/.codex/config.toml`, using the same absolute path:

   ```toml
   sandbox_mode = "workspace-write"
   approval_policy = "on-request"

   [sandbox_workspace_write]
   writable_roots = ["/absolute/path/to/codex-workflows-state"]

   [shell_environment_policy]
   experimental_use_profile = true
   set = { CODEX_WORKFLOWS_STATE_DIR = "/absolute/path/to/codex-workflows-state" }
   ```

   `workspace-write` permits normal repository edits, `writable_roots`
   additionally permits the external learning-state writes used by these
   workflows, and `on-request` keeps out-of-sandbox actions gated by approval.
   `experimental_use_profile` tells Codex to load the user shell profile when
   it constructs command environments, so the rbenv shims reach sandboxed
   commands without a machine-specific static `PATH`. The option is documented
   in the current
   [Codex configuration reference](https://developers.openai.com/codex/config-reference/),
   despite retaining its experimental name.

   Merge these keys into existing tables rather than defining a TOML table
   twice.

3. Confirm standing learning capture. The installer maintains the canonical
   global instruction block from
   [`skills/skill-retro/assets/global-agents-learning.md`](skills/skill-retro/assets/global-agents-learning.md)
   in `${CODEX_HOME:-$HOME/.codex}/AGENTS.override.md` when that file exists,
   otherwise in `AGENTS.md`. It authorizes sanitized observation capture;
   review and existing-state changes need their own authority. Existing unrelated instructions
   are preserved. `./install.sh --check` fails when the managed block is absent,
   stale, malformed, or left in the inactive global file. See
   [Repository Maintenance](docs/repository-maintenance.md#user-global-instruction-setup)
   for ownership and precedence details.

4. Restart Codex or open a new thread, then have that new session verify the
   setup. An already-running session can retain the `PATH` it captured before
   the profile policy changed.

   ```sh
   command -v ruby
   ruby --version
   codex --strict-config --version
   ./scripts/check-ruby-runtime.sh
   ./skills/skill-retro/scripts/retro-state.rb validate
   ./install.sh --check
   ```

   `command -v ruby` should resolve to the rbenv shim. Inside this checkout, the
   two Ruby checks should report the exact version in `.ruby-version`.

After pulling skill changes, run `./install.sh` again. See
[Repository Maintenance](docs/repository-maintenance.md) for installation
details, validation, CI, and local tooling.

## Configure private resources

Use this for private project records, writing samples or a curated R collection.
The installer leaves these optional settings and documents alone.

On each computer, create `${XDG_CONFIG_HOME:-$HOME/.config}/codex-workflows/resources.json`
outside Git. Use absolute paths as seen by that computer. Omit unused
fields. Keep the file local even when sharing the guides.

```json
{
  "knowledge_root": "/absolute/path/to/codex-knowledge",
  "r_datasets": {
    "manifest": "/absolute/path/to/collection/R-datasets-manifest.tsv",
    "helpers": "/absolute/path/to/collection/loaders.R"
  }
}
```

Use an ordinary private directory for `knowledge_root`. To share guides,
point it at the local path of a synchronized folder available offline.
Keep it outside Git and the local learning store. If you also share learning
records, put the guides **beside** the exchange in a separate folder.
The skills look up documents relative to `knowledge_root`.

| Resource | When it matters |
| --- | --- |
| `ARTICLES.md` | [Article ideas](#article-ideas) and where to resume unfinished writing across projects. |
| `projects/<owner>/<repository>/INDEX.md` | Current handoffs, earlier audits, experiments and decisions for a checkout. |
| `requests/` | [Research inbox](#research-inbox) for work and results exchanged between a Mac and WSL. |
| `topics/INDEX.md` | Findings that may transfer between projects, with links to their evidence. |
| `datasets/r-benchmarks.md` | Memory guidance by machine for choosing datasets and components, collection provenance, graph conventions and loading examples. Check against the current manifest or catalog. |
| `writing/technical-style.md` | The author's preferred complete samples, supplementary examples and notes for writing in their voice. |

### Private project records

Use [`$project-knowledge`](skills/project-knowledge/SKILL.md) to recover prior
decisions and preserve evidence even when there is no plan. Choose a local
directory for one computer or a private synchronized directory
to resume work across machines. Only sync material you can share there.
Leave secrets, logs, build trees and large generated inputs out. From a checkout,
run the installed Python 3 helper to see where records belong:

```sh
python3 "${HOME}/.agents/skills/project-knowledge/scripts/project-path.py"
```

It reads the GitHub `origin` over SSH or HTTPS and prints a path without
creating it. For another host, a renamed project, a fork that needs a separate
key or a checkout without an origin, set a unique local key on each machine:

```sh
git config --local codex-workflows.project example/research
```

Create the directory when you have something to preserve. Start `INDEX.md`
with the current decision, source revision and next step. Link relative paths
to the relevant reports and record what failed and when to revisit it.
On another computer let sync finish and try asking which approaches have
already been ruled out. Verify the answer against the underlying evidence.
See [working material and recovery](skills/planning-workflow/references/plan-file-visibility.md)
for migration and publication boundaries.

### Article ideas

Say “This should be an article” in the conversation where the idea came up.
The [article ideas skill](skills/article-ideas/SKILL.md) keeps a single private
list for website pieces, notebooks, vignettes and revisions. Choose a home
later. As you work, keep a link to the draft and the next step with the idea.

To start a new collection, create `ARTICLES.md` once under `knowledge_root`.
On another machine, let the existing file sync before asking “Use $article-ideas
to check this machine for unfinished writing and update the list.” Ask “What
could I pick up today?” for a read-only summary.

With the private browser available, ask “Use $article-ideas to regenerate
the research and writing browser after the latest Frolic.” Explore questions,
possible articles and drafts together. The view is generated locally from
the shared records. See `writing/browser/README.md` under `knowledge_root`
for the replay instructions.

### Research inbox

Use the [research inbox](skills/research-inbox/SKILL.md) to hand work between
two laptops without copying prompts or remembering project paths. Install the
skills on both machines and point each local `knowledge_root` at the same
private folder. Keep it available offline. On Windows, run the helper inside
WSL with the Linux installation and its view of the Windows sync folder.
There is no background service.

1. On either machine, ask “Prepare the handoff in this project and send it to
   the other laptop.” The first send creates the inbox. The packet stays with
   the project. The request points to it and records its identity.
2. After sync, ask “Use $research-inbox. Anything from the Mac?” from any project.
   This only checks. Pick the work and say when the machine is available for
   builds, timings or a rotation. You can leave either computer free.
3. As each result is ready, the investigator posts a reference to the study.
   Ask “What's back from Intel?” for a read-only summary. Ask to reconcile
   the results and close the request when you're ready to record the decision.

For a read-only check from a Mac or WSL shell, run

```sh
python3 "$HOME/.agents/skills/research-inbox/scripts/inbox.py"
```

Each request has its own directory. The sender writes the request and eventual
resolution. The recipient writes numbered replies. Leave these files to the
helper. A missing folder, incomplete sync or conflicting copy needs investigation.
An inbox entry cannot tell you whether the other laptop is currently busy.

### R dataset collection

The [dataset skill](skills/local-r-dataset-manifest/SKILL.md#manifest-contract)
defines the supported bundle format. Keep the manifest beside its local
bundles. Rows use paths valid on that machine. `helpers` points to the file
containing the relevant R functions. The validator reads neither that file
nor any startup profile. It uses Python 3 to read JSON. Pass `--manifest PATH`
to bypass settings entirely with base R.

Validate from any directory after installation. This checks all rows and
discards the draft, leaving the collection unchanged.

```sh
Rscript --vanilla "${HOME}/.agents/skills/local-r-dataset-manifest/scripts/validate_manifest.R" --draft /dev/null
```

### Load shared R benchmarks on demand

Use a private folder you trust. The shared catalog lists the available bundles, their dimensions,
download sizes and approximate memory use. You can browse it without opening any datasets.
Keep the original collection and its machine-specific manifest on the computer that maintains them.

On the receiving computer, set `r_datasets.remote` in the local `resources.json`. You can keep an
existing local `manifest` and `helpers` alongside it. Choose one of these ways to reach the folder.

- **On demand with [rclone](https://rclone.org/install/)**. Run `rclone config` once to authorize
  a remote, then set `remote` to a value like `storage:private/benchmarks`. Keep the folder out
  of desktop sync on this computer, for example with
  [Dropbox selective sync](https://help.dropbox.com/sync/selective-sync-overview).
- **Existing folder**. Set `remote` to the absolute path of a mounted or synchronized folder.
  The loader reads it in place. Your sync client controls disk usage and may download opened files.

Python 3 reads the private settings. With R 4.5 or newer, you can also pass a local folder as
`root` to `benchmarks$load()` and use R alone. Older R versions use Python 3 for SHA-256.
The catalog has one row per file. A dataset with both `X` and `graph` rows also supports a full
load. Both rows must come from the same original bundle.

```r
source(file.path("~/.agents/skills/local-r-dataset-manifest", "scripts", "benchmarks.R"))
available <- benchmarks$load()
print(available[c("file", "components", "bytes", "object_bytes")])
name <- available$file[available$components == "X"][1L]
graph <- benchmarks$load(name, "graph")  # labels and saved neighbors
x <- benchmarks$load(name, "X")          # feature matrix
bundle <- benchmarks$load(name)          # original list
```

Each load checks file size and SHA-256. Sum both rows for a full download. `object_bytes` estimates
the R objects alone. Allow extra memory for analysis. With rclone, the cache under
`tools::R_user_dir("codex-workflows", "cache")` keeps the catalog and the parts already fetched
for one dataset per remote. Switching datasets needs space for the incoming files until they pass
verification. Use `benchmarks$load(name, refresh = TRUE)` to refresh a dataset and its catalog
together. If verification fails, you can still load the previous cached version without refreshing.
Use `benchmarks$load(refresh = TRUE)` to refresh just the catalog after publication.
An interactive profile can source the script inside a function and forward calls to
`benchmarks$load(...)` without contacting storage at startup.

### Publish shared R benchmarks

On the source computer, configure the local manifest and set `r_datasets.remote` to the absolute
path of the private sync folder. Source the same script. Use only names authorized for sharing.

```r
benchmarks$publish()                 # preview local names missing a split pair
benchmarks$publish(names_to_share)   # vector of selected local manifest names
```

The publisher validates the selected originals and checks that each saved part reads back
unchanged. It stores each feature matrix once in an `.x.rds` file. The `.graph.rds` file holds
the rest of the original list, including any extra metadata, with an empty slot for the matrix.
For a graph-only export it saves just `Y` and `nn`. The portable catalog records the original
digest as `source_sha256` and excludes local paths and manifest notes.

The preview checks whether both files are present. Publishing an unchanged source restores
missing parts and skips complete pairs. If a file conflicts, check the destination before
authorizing replacement. Use `benchmarks$publish(name, replace = TRUE)` for an intentional
correction or to upgrade a graph-only export to a full pair. Even if the graph file is missing,
the upgrade requires `replace = TRUE`. It publishes the feature matrix and extra metadata,
so confirm that both can be shared.

The publisher preserves unselected entries and writes the local catalog last. Wait for sync
to finish before refreshing other computers. For manual transfer,
use `benchmarks$prepare(directory, full = full_names, graph = graph_only_names)` in a new private
directory. A dataset can appear in only one of the two selections. The standalone catalog
omits all other datasets. Keep provenance and graph conventions in the private guide.

### Bring an existing collection to another installation

On WSL, use Linux paths for the local collection and the mounted Windows
path for synced guides. Check `datasets/README.md` under the shared root
for any private migration notes. Verify the existing files before saving
settings. A missing drive is a reason to stop and check the mount. Leave
bundles and manifests in place. Do not copy another computer's settings.

After updating and installing, try an ordinary request to pick a suitable
local dataset and explain its graph conventions. Check the answer against
the local manifest. For writing, ask which preferred article fits a topic
and verify the choice against the guide. A successful validation alone
doesn't establish either lookup.

## Share learning through a synchronized folder

If you use several computers, you can share learning records across your own
installations. Keep the local setup above on each computer. The helper reads
and writes ordinary files in a private folder. Your sync client copies them
between computers. The helper needs no provider API key, plugin or scheduled job.

Any computer can run a combined review. Run one at a time. When switching
computers, let both finish syncing before starting the next review.
Capture can continue during reviews.

### Dropbox example

On macOS and WSL, use a private Dropbox folder marked
[available offline](https://help.dropbox.com/sync/access-files-offline).
The WSL setup was tested with the Windows Dropbox client and the corresponding
[mounted Windows path](https://learn.microsoft.com/en-us/windows/wsl/file-permissions).
Before previewing the exchange, check in Windows that the entire folder has finished
downloading. WSL can list online-only files and fetch individual files as you open them.

On WSL with `workspace-write`, **keep the Dropbox exchange out of `writable_roots`**. Under
`[sandbox_workspace_write]` in `~/.codex/config.toml`, keep the native
`CODEX_WORKFLOWS_STATE_DIR` path from [Set Up A Laptop](#set-up-a-laptop). If you previously
added the exchange's `machines/<alias>` path, remove that entry and restart Codex. Preserve
unrelated roots.

The Linux sandbox can create temporary directories for
[protected paths](https://learn.chatgpt.com/docs/agent-approvals-security) such as `.git`,
`.agents`, `.codex` and `.aws` under each writable root. Even an empty directory left behind
in a machine folder can cause the helper to reject the exchange. Local capture still works
with just the native root. On other platforms, limit any routine export grant to this computer's
`machines/<alias>` folder. Setup, [export retries](#retry-deferred-dropbox-exports) and shared
reviews may need approval to write to Dropbox.

### Prepare each computer

1. Update this checkout, validate the existing local store with the source
   helper, then install and check parity. Back up that store privately outside
   Git and synchronized folders before migration. Review historical records
   for sensitive content before approving publication. Helper checks cannot
   spot every secret. Never sync the entire state directory or Codex home.
2. Choose a dedicated private exchange folder outside Git. Make its contents
   available offline on each computer. Keep `CODEX_WORKFLOWS_STATE_DIR` on
   the native filesystem outside the sync folder. On WSL, run the helper
   from a Linux login shell.
3. Save a private settings file outside Git and synchronized folders. Set
   `directory` to this computer's absolute local path to the exchange. The
   same folder can have different paths on different computers. Choose a distinct
   lowercase alias per installation. Keep personal names and hostnames out
   of aliases. The helper saves its own settings in the local state root.

```json
{"directory":"/absolute/path/to/private/exchange","machine":"alpha"}
```

From this checkout, set the two shell variables for the following examples.

```sh
helper=./skills/skill-retro/scripts/retro-state.rb
settings=/absolute/path/to/private/settings.json
"$helper" validate
```

### First computer only

Use an existing empty folder. Initialization publishes all validated learning
records. The original local files stay in place.

```sh
"$helper" exchange-init --file "$settings"
"$helper" exchange-status
```

### Join an existing exchange from WSL or another computer

Use the same synced folder and a **different** alias. Wait until the latest
batch and machine directories are visible. Check the first computer's last
published head against the latest file in `shared/` when available. Preserve
the existing local history, including independent work. Run the read-only
preview first. Never initialize a second exchange to resolve a missing folder.

```sh
"$helper" exchange-preview --file "$settings"
```

Check the combined count and any conflicts. With migration authorized, join
only after reconciling divergent records. Joining publishes compatible local
records and imports the combined history. Matching intake already reviewed
elsewhere stays closed. A conflicting identity needs human judgment.

```sh
"$helper" exchange-join --file "$settings"
"$helper" validate
"$helper" exchange-status
"$helper" review-queue
./install.sh --check
```

To have Codex handle a returning computer, use this request from the updated checkout.

> Follow the README to join this computer to my existing learning exchange.
> Preserve and back up local history, check privacy, preview the
> combined state, join if compatible, and verify capture and review access.
> Stop on conflicting histories. Do not triage anything.
> Also follow [private resource setup](#configure-private-resources) for any
> existing sibling codex-knowledge folder. Preserve local settings, verify
> the existing collection and test discovery without moving data. Report
> missing resources and differences between installations.

### Retry deferred Dropbox exports

If `record-observation` reports `Captured locally. Exchange failed`, the native inbox already
holds the observation. Keep its `RC-*` ID. **Do not capture it again.**

Retry on the computer that saved it before reviewing on another computer. Use the same
`CODEX_WORKFLOWS_STATE_DIR` and a shell with write access to the configured exchange.
On WSL, use a Linux login shell outside the sandbox or approve the specific retry in Codex.

```sh
helper="${HOME}/.agents/skills/skill-retro/scripts/retro-state.rb"
"$helper" exchange-send && "$helper" exchange-status
```

`exchange-send` sends all missing inbox observations from this installation. It skips IDs
already visible in the exchange, so repeating the command is safe. It does not start a review.
Check `exchange-status` for local visibility. Its `local_only` count includes other record types,
so it can stay above zero after a successful retry. Wait for Dropbox to finish syncing before
switching computers. The helper cannot confirm cloud delivery.

The [shared review procedure](skills/skill-retro/references/state-protocol.md#shared-reviews)
explains review markers, offline capture, recovery and the limits of sync checks.

## R CI Maintenance Example

[`prompts/weekly-r-ci-updates.md`](prompts/weekly-r-ci-updates.md) combines
`$dependabot-pr-maintenance`, `$github-actions-hardening`, and `$r-ci-hardening`
to maintain GitHub Actions dependencies across R package repositories. Use it
weekly or when a batch of Dependabot action updates has accumulated, with the
skills installed and `gh` available.

From this repository, send:

```text
Run prompts/weekly-r-ci-updates.md.
```

On first use, Codex walks you through the GitHub account, repository owners,
checkout roots, and mode, reusing any existing local entry-point settings you
provide. Codex saves approved defaults for future runs outside Git at
`~/.config/codex-workflows/weekly-r-ci-updates.yaml` (under `XDG_CONFIG_HOME`
when set). Later runs load that file automatically. You can ask Codex to update
the saved settings whenever your scope changes.

Review mode is the default and validates without changing GitHub state. Ask for
`mode: merge` to authorize the scoped updates, CI reruns, fixes, and merges
described in the prompt. Merge permission applies to one run unless you explicitly
save it as the default. An optional `repositories` list limits maintenance to exact
`owner/name` identities, including repositories without local checkouts. Omit it for
owner-wide discovery.

When running outside this repository, reference the shared prompt by its
absolute path, or keep a local shortcut to it. Start the maintenance chat in
your checkout parent directory with access to the configured roots.

## R Tooling Maintenance Example

[`prompts/weekly-r-tooling-updates.md`](prompts/weekly-r-tooling-updates.md) maintains local Air and
lintr installations together with explicit CI version pins and failing formatting/lint gates.
Run it weekly or when a stable release is available. It trials releases against the actual local
OS and R installation, validates repository changes in disposable clones, and verifies hosted CI.
Set `local_environment` for WSL or another supported local environment.

From this repository, send:

```text
Run prompts/weekly-r-tooling-updates.md.
```

First-use setup proposes settings and asks about unresolved choices. Approved settings live outside
Git at `~/.config/codex-workflows/weekly-r-tooling-updates.yaml`, under `XDG_CONFIG_HOME` when set.
For example, replace these illustrative account, repository, and checkout values with your own:

```yaml
github_host: github.com
github_account: your-login
mode: review
repositories:
  - your-org/your-package
excluded_repositories: []
checkouts:
  your-org/your-package: /absolute/path/to/your-package
local_environment: this machine
publication: pull_request
tool_opt_outs: {}
```

Review mode uses temporary installations and source copies without replacing active tools or
publishing changes. Choose `mode: upgrade` to authorize validated local installation, scoped source
and CI changes, and publication. `publication` chooses upgrade PRs or direct default-branch pushes;
repository review requirements still apply. Exclusions prevent repository inspection and changes.
Per-repository `tool_opt_outs` can disable Air, lintr, or both; deliberate existing opt-outs remain
in force. Mapped checkouts are preserved, and unmapped repositories use disposable clones.

To run both maintenance phases, give the same invocation or weekly automation both lines:

```text
Run prompts/weekly-r-ci-updates.md.
Run prompts/weekly-r-tooling-updates.md.
```

Each prompt loads its own saved scope and mode. The combined run shares one continuation record and
uses a temporary heartbeat across CI waits only when active runtime policy permits it; otherwise it
keeps checking in the current chat. The weekly schedule stays unchanged and pending phases remain
explicit. Reference both prompts by absolute path when invoking them from another directory.

## PR Review Follow-Through Trial

Use [`prompts/pr-review-follow-through.md`](prompts/pr-review-follow-through.md) on the next
suitable PR: one with a narrow accepted scope and reviewer feedback expected during a two-hour
window. Replace `PR_URL` with its URL:

```text
Run prompts/pr-review-follow-through.md for PR_URL.
```

The invocation authorizes in-scope fixes, tests, commits, ordinary pushes to that PR's branch, and
concise replies to its review feedback. Merging remains outside this trial. The prompt handles one
new review round and its validation, using the [shared GitHub procedures](prompts/procedures/github.md)
for access, checkout preservation and continuation. Active runtime policy determines how waiting
continues. An interrupted chat without confirmed resumption leaves follow-through unverified.

The result reports feedback dispositions, validation, owner interventions, and cleanup. A window
with no new feedback is inconclusive. Use an absolute path to the prompt from another checkout.

## Learning And Introspection

`$handoff-triage`, `$skill-retro-triage` and `$learning-process-review` are repository-local. Run
Codex from this checkout when invoking them. The producer skills remain
user-scoped so they can collect evidence from other repositories.
Captured observations go directly to `$skill-retro-triage` for review.
`$learning-process-review` is a broader review route and is not a prerequisite.

The managed learning instructions ask agents to examine the journey while work
unfolds, using the user's objective and applicable guidance to notice concerns
beyond named failure signals. Observation capture preserves
qualifying evidence from that judgment without inventing a record
for every task. See [value-stream judgment](skills/skill-retro/references/value-stream.md).

| Moment | Entry point | Scope |
| --- | --- | --- |
| During substantive work or at a meaningful boundary | `$skill-retro` | Capture concrete observations once; no remedy or skill classification required. |
| When private ideas need review | `$handoff-triage` | Check dated project notes against current work and investigate the most consequential open question. |
| When observations need review | `$skill-retro-triage` | Judge the evidence, choose remedies or verification, and complete authorized actions. |
| For a focused question or useful review reminder | `$learning-process-review` | Review the requested learning-state or public-skill scope and complete authorized follow-up. |
| For a requested or justified full public audit | `prompts/skill-repository-retrospective.md` | Inspect the public corpus without private learning state. |

Run `$handoff-triage` on demand from this checkout after [configuring private resources](#configure-private-resources).
It finds top-level `topic-YYYY-MM-DD.md` notes in the private project directory even when
unindexed. It skips the old `morning-handoffs-*` prompt and remembers decisions by content
in `HANDOFF-REVIEWS.md` alongside the notes. Each open item shows its review history.
If the note or its reviews change after a scan, the helper rejects the stale decision.
Let sync finish before switching machines. Use `$handoff-triage dry run` to preview without
writing. This does not schedule work or enroll proposals in the observation queue.

`$learning-process-review` supports focused public-skill questions, private learning-state reviews,
and full audits. A due artifact reminder prompts a judgment about useful scope; it does not add
a full audit automatically. The repository prompt is the direct entry point for the same full
public audit. Its findings exclude private state, and source changes need invoking authority.

For a focused question about how the learning machinery affects ordinary work,
or to explore another machine's local evidence, use:

> Use `prompts/learning-process-investigation.md` to investigate the learning
> process using this machine's evidence. Report findings before making changes.

This prompt and `$learning-process-review` provide direct and supervised routes
to the same focused investigation. Use it for a concrete unresolved question or
within an existing process review when deeper downstream tracing would help;
it adds no cadence and does not complete the broader review or public artifact
audit. The broader skill retains responsibility for authorized drains and
review follow-up.

Use 10 observations or 14 days after enabling capture as the first process-review reminder.
Thereafter use the previously agreed trigger; absent one, the default is five new observations or
14 days after the last review. Judge useful scope when reminded; this does not schedule a task
or require a full audit.

Material loop changes with uncertain benefit can use
[bounded experiments](skills/learning-process-review/references/loop-experiments.md)
in existing ledgers. Process review judges their benefit and operating cost alongside undrained
observations. `$papercut-capture` remains a compatibility entry point to the unified capture skill.

The external helper marks this artifact audit due at approximately ten retained observations or
legacy candidates first reviewed after the last completed repository audit. Reconsiderations do not
count again; archive cleanup or backdated review times can reduce the estimate:

```sh
"${HOME}/.agents/skills/skill-retro/scripts/retro-state.rb" artifact-audit-status
```

To invoke that same artifact audit directly, run the prompt from the repository
root:

> Use `prompts/skill-repository-retrospective.md` to audit this repository and
> report findings before making changes.

When state recording is authorized, `learning-process-review` records a successfully completed
audit, supplying the next reminder cutoff.

## State And Maintenance

The installed helper is available from any project repository:

```sh
"${HOME}/.agents/skills/skill-retro/scripts/retro-state.rb" template observation
"${HOME}/.agents/skills/skill-retro/scripts/retro-state.rb" review-queue
"${HOME}/.agents/skills/skill-retro/scripts/retro-state.rb" validate
```

If `CODEX_WORKFLOWS_STATE_DIR` is unavailable, `$skill-retro` routing prints a
paste-ready observation instead of writing it.

The complete record lifecycle is documented in the
[External Retrospective State Protocol](skills/skill-retro/references/state-protocol.md).

Use [skill-repository validation](skills/codex-skill-repo/SKILL.md#validation) to select local
checks and installation steps for accepted changes. Prose-only edits use scoped checks; full CI
remains required for every change.

Use `./scripts/audit-skill-drift.rb` for drift checks and size/growth review leads. See
[Repository Maintenance](docs/repository-maintenance.md) for the full
validation and publication workflow.

## License

This repository is licensed under the [MIT License](LICENSE).

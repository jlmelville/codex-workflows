# Documentation Validation

Use this when an article, vignette, README example, or declared self-contained
chunk needs evidence from a fresh R session.

## Choose The Boundary

Before citing a render as execution evidence, distinguish the chunks it ran from illustrative
code and examples checked separately. Plain fenced R blocks and chunks with `eval = FALSE`
need a separate check to establish that they run.

Run an example advertised as self-contained with only its documented setup. Earlier chunks can
supply objects, attach packages or change options.

When an optional example could change state used later, run the relevant steps in reading order
with representative inputs, including steps the render skips. Compare the next dependent step
with and without the example. Check that it still uses the intended inputs and produces the
expected result.

When the current package must be available, distinguish dependency setup from
source installation. Use the repository's normal dependency workflow first.
If dependencies are already available but a higher-level development helper
still attempts unavailable dependency planning, install the current source
directly into an explicit temporary library and put that library first for the
render.

When `NEWS.md` structure or intervening prose is in doubt, install the built candidate in a temporary
library, call `utils::news()`, inspect the latest `Version`, `Category`, and `Text`, and display the full
database. If `print.news_db()` fails because Date metadata is absent, use
`print(as.data.frame(news_db))` on the parsed object; a display failure does not imply a parser failure.
If an entry is missing, compare the installed `NEWS.md` with the source before changing headings.
R can install the file intact while its reader skips an unnumbered development section.

## Validate The Claimed Lesson

Even when the code runs, verify that the prose interprets the output correctly and accurately
describes how the example was selected and reproduced. For each pivotal empirical claim,
identify maintained evidence that directly supports it. Keep the prose, executed parameter
values, tables, plots, selection and provenance account, and public reproduction boundary
aligned with that evidence. When the claim derives from generated output, add hidden semantic
checks using stable status classes, equivalence relations, or inequalities rather than fragile
exact iterations and floating-point snapshots.
Even a cost inequality can reverse after a small numerical perturbation. If
either ordering is valid, report the computed costs and assert the behavior
the example demonstrates.
Before ranking displayed scores across scales, labels, methods, or metrics,
establish that their baselines and normalizations are comparable. When they are
not, interpret each score against its own baseline instead of treating the
largest raw value as best.

## Preserve Technical-Article Integrity

Keep article code, visible output and interpretation aligned with the reader's task.

When removing a benchmark comparison, recheck whether workload restrictions such as holdouts
still serve the remaining comparisons. If the workload changes, regenerate the affected results
and reconcile the reported input sizes in the article.

Hidden semantic checks normally need no narration; explain their underlying invariant only when it
independently helps the reader. Inspect the rendered article to confirm that hidden chunks do not
leave visible transitions or references without their payoff.
During final technical reconciliation, map each hidden assertion to visible
code, output, prose, or a declared executable example. Move unmatched schema
or coverage assertions to package tests or the API reference that owns them.
When prose or a decision table compares several result or dataset families,
enumerate structurally distinct shapes and decision-material outliers under the
stated selection criterion before claiming a common contract or ranking. When
an article delegates a demonstrated workflow to a reference page, verify that
the reference documents the exact input shape used.

## Review Planned Articles In Two Stages

When an execution plan and documentation guidance both govern a substantial
article revision, use the plan to preserve scope, factual obligations, state,
and validation, while the reader task controls visible order, terminology, and
explanatory depth. Draft the shortest question-to-payoff reader path before
mapping the plan's obligations onto it. Keep that mapping as a coverage ledger;
put an obligation into visible prose only when it changes what the reader does,
observes, interprets, or concludes.

Freeze and render the exact article, then follow `$planning-workflow`'s
[review-packet contract](../../planning-workflow/references/audits-and-review-packets.md#review-packets)
for cold-packet contents, withheld plan context, and later plan-aware
reconciliation, and its
[bounded independent-review contract](../../planning-workflow/references/audits-and-review-packets.md#bounded-independent-review)
for correction and re-review limits. In the cold stage, ask whether the named
reader can reach and use the promised payoff, whether terminology or
implementation machinery appears before it is needed, and whether visible
headings, navigation, and links support the path. In the technical stage,
confirm that editorial compression preserved required contracts, examples,
semantic witnesses, and validation. Keep rendering, executable checks, and
deterministic link checks as separate evidence; neither review stage substitutes
for them.

If the review packet transforms or packages the rendered article, treat the
delivered file as a separate validation boundary. Inspect that exact file after
transformation and before recording its immutable identity or sending it.
Preserve every site-level script, stylesheet, asset, and interaction that the
artifact or prose promises, or state explicitly which behavior the portable
packet excludes.

## Render A Working-Tree Review

For a tracked R Markdown article whose equations or code make a source diff hard to review, generate
an optional current-side HTML copy:

```sh
review_dir="$(mktemp -d "${TMPDIR:-/tmp}/article-review.XXXXXX")"
python3 "${HOME}/.agents/skills/r-docs-pkgdown/scripts/render-rmd-review.py" \
  vignettes/articles/example.Rmd --base HEAD --out "${review_dir}/article-review.html"
```

For browser inspection requiring HTTP, use the
[local preview recipe](pkgdown.md#build-notes) with `preview_root="$review_dir"`.

Use the actual article path and a new output file in an existing directory. The helper compares the
working tree, including staged changes, with the selected commit; expands changed lines to complete
paragraphs, lists, code fences, display math, or fenced divs; and adds accessible change navigation.
Deleted text is omitted, including deletion-only diffs, and the artifact states that limitation.
Review removals in Git. Front-matter edits, reference-definition edits, raw HTML blocks, raw TeX
environments outside `$$` or `\[` display math, and malformed block delimiters require source review
instead of an inferred highlight. Responsive `srcset` assets require separate asset review.

Rendering requires Python 3, Git, R, rmarkdown, and Pandoc and executes the document's chunks with the
original source directory as their working root. Prepare its ordinary package and data dependencies
first. The temporary copy uses standard self-contained HTML with embedded MathML; site themes,
plugins, and original output-format options are outside this portable review. Source-level chunk
options still apply. The source file is preserved; chunk side effects follow the document's code.

Before publishing the new file, the helper checks region counts, unique navigation controls, and
embedded assets, and rejects source changes during rendering. Inspect the exact delivered HTML for
layout and interaction quality as well. `render-rmd-review.py --self-test` checks block and artifact
contracts without R; `--self-test-render` additionally exercises real math, tables, relative data,
chunk output, figures, nested divs, lists, deletion-only changes, and output preservation.

## Inspect Rendered HTML

Use `${HOME}/.agents/skills/r-docs-pkgdown/scripts/inspect-article-html.py FILE`
for IDs, local links/assets, HTML fragment targets, and embedded MathML; see
`--help`. Pass `--root SITE_ROOT` for a site tree. JSON distinguishes findings
from incomplete inspection. This read-only check does not render or fetch URLs;
retain browser review for layout and interactions.

## Inspect Rendered Numerical Tables

Inspect rendered table cells in addition to their source objects. Fixed decimal
rounding can display a meaningful nonzero value as zero, a near-one value as
exactly one, or erase relative scale while the build and hidden semantic checks
still pass. Choose precision that preserves the reader's interpretation near
meaningful boundaries, baselines, thresholds, and decision cutoffs. When
magnitude is part of the lesson, use significant-digit or scientific formatting
for small or wide-ranging values, then confirm that the table and adjacent
interpretation describe the same computed quantity.

## Precomputed Stochastic Figures

When an article interprets a precomputed figure from a stochastic numerical
method, regenerate the selected artifact through the documented public recipe.
Freeze upstream stochastic inputs, reset the seed immediately before each
sampled call, and compare the regenerated artifact when exact identity is an
appropriate contract. If the numerical representation is non-unique, validate
the identifiable object or subspace and then explicitly recheck every
orientation-dependent caption, representative selection, and visual claim.

## Figure-Led Articles

Apply [figure-style.md](figure-style.md) when the review concerns palette
semantics, preservation of existing reader value, accessibility text, display
size, or enlargement behavior. Keep the execution and evidence checks below as
separate validation boundaries.

Keep the shortest useful user action and observation on the main reading path.
Before compressing a visual empirical study, collect positive, adverse, stable
or no-change, and mechanism-distinguishing views; diagrams and aggregate tables
do not replace them. For factorial or multi-axis work, cross those roles with
each axis, use an invariant metric that detects its effect, and retain
clear-change plus little-change cases or state the missing scope. Keep post-hoc
visual interest qualitative unless a preference criterion was predeclared.

Simplify the example before folding long code. Use existing data and plotting
helpers when they keep the reader's task clear. If the full recipe still
obscures that task, keep the short example inline and put the complete
reproduction in a tracked companion script behind a collapsed details block.
Parse and smoke-test the companion independently of the full render.

Inspect thumbnail alignment and figure-text order in the rendered article.
When a plot highlights observations selected by an estimator, subspace, or ranking,
keep the exact source objects adjacent to that originating plot and state its
ranking scope before a nearby panel introduces another ranking. If highlighted
points coincide, preserve their markers at the true coordinates and offset only
the labels, adding short leader lines when needed. When several highlights need
leaders, choose label placements jointly to avoid other highlighted markers,
labels, leader segments, and plot boundaries, and stop each segment short of
the marker edge and label glyph.

When a lesson-bearing figure shows hover, selection, animation, or another
transient widget state, treat automated widget generation and capture of that
state as separate artifact boundaries. Reproduce the widget through the
tracked recipe; for the capture, either maintain deterministic event injection
or record a bounded manual recipe naming the viewport, state trigger, and
output filename. Do not treat a rest-state static export as proof that an
interaction-state screenshot is reproducible.

## Place Companion Code Deliberately

Choose the distribution boundary before locating companion code. Keep essential
code inline, use build-ignored infrastructure only for website reproduction,
and use a build-included location for installed users. Inspect `.Rbuildignore`
and the source archive, then exercise only the source, built, installed, and
website contexts the prose claims.

Validate a distributed reproduction companion from the reader's promised
starting point, in a fresh working directory with only declared packages and
obtainable inputs. If the promise includes computing the example, exercise data
generation or public acquisition through fitting and the promised output. For
costly acquisition, use a bounded representative check and state the untested
scope. A saved-result redraw is sufficient only when that is the reader's task;
name and validate that narrower boundary.

When `knitr::read_chunk()` supplies displayed code, check that the pkgdown article build finishes
resource discovery and that the final page contains the expected code. Discovery can process a
temporary copy without the companion after writing the HTML. If that fails, guard the setup call
with `file.exists()` and set `purl = FALSE` on that chunk so extraction also skips it. Verify the
distributed script separately. The guard can hide a missing script and leave a blank example.

A document rendered on several surfaces has several link roots. Resolve every
relative target in each output tree; when an installed vignette links to a
website-only article, use its canonical absolute URL. Validate both installed
HTML and final pkgdown output.

For each promised non-image download, build and serve the final site and request
the public URL. Require a successful response and expected representation, not
only a rendered anchor. Files under `pkgdown/assets/` become website-root
relative, so select and test that URL deliberately.

## Mathematical Catalogue Articles

When an article promises a comprehensive catalogue of implemented formulas,
inventory every entry's authoritative source, implemented domain, standard
start, known correction, and witness state before drafting. Prototype each
distinct formula shape, then independently transcribe and compare every
published formula at a nontrivial deterministic point with an entry-appropriate
absolute-plus-relative tolerance. Do not claim completeness while any entry
lacks source reconciliation or a numeric witness. Keep the duplicate oracle as
private documentation evidence unless users have a separate need for that API.

## Fresh Temporary-Library Article Builds

Use the bundled helper from an R package root when dependencies are already
available but the current package needs a fresh isolated install. It installs
the source into a temporary library, puts that library first, uses a writable
temporary cache and render destination, and removes all temporary output after
the check:

```sh
Rscript --vanilla "${HOME}/.agents/skills/r-docs-pkgdown/scripts/validate-document.R" --rmarkdown path/to/article.Rmd
```

For a configured pkgdown article, pass its full registered article key, including any subdirectory
prefix, rather than a source path or basename. For example, an article registered as
`articles/example` needs that complete key:

```sh
Rscript --vanilla "${HOME}/.agents/skills/r-docs-pkgdown/scripts/validate-document.R" --pkgdown articles/example
```

The helper does not acquire dependencies; a missing one is a setup result. Its
temporary output proves execution, not final visual quality.

When the claim concerns files that survive `R CMD build`, add `--build-source`.
Use one `--expect-installed-doc RELATIVE-PATH` per required file beneath the
installed package's `doc/` directory. The helper rejects installed-artifact
checks against a direct source-directory install.

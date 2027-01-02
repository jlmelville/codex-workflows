---
name: r-docs-pkgdown
description: Maintain R package help, articles, and pkgdown sites, including roxygen generation, documentation metadata, and publishing setup.
---

# R Docs and pkgdown

Use this for documentation and pkgdown work in R packages.

## Documentation Rules

- Use [`$technical-writing`](../technical-writing/SKILL.md) to draft, revise or review
  substantive prose in the README, help or articles. Use the reader's task to decide
  which explanations and comparisons belong. Skip this step for incidental edits.
- Keep README focused on installation, quick start, and links.
- For GitHub installation instructions in new or refreshed READMEs, prefer
  `pak::pak("owner/repo")` over deprecated `devtools::install_github()`.
- Check that the installation recipe supplies the packages required by the displayed quick start.
  When that path uses optional dependencies, request those explicitly or add an adjacent install
  step; a package manager's default dependency selection may include only hard dependencies.
- Move long method explanations, literature notes, and extended examples into
  pkgdown articles.
- When an article or vignette labels a chunk self-contained or copy-paste-ready,
  run that bounded chunk in a fresh environment containing only its declared
  setup. A successful full render does not prove independence when earlier
  chunks can supply mutable objects or state.
- For bounded fresh-session checks, semantic witnesses for generated claims,
  technical-article editorial integrity, precomputed stochastic figures, or
  figure-led articles with long reproduction code, follow
  [validation.md](references/validation.md).
- Check README, NEWS, CRAN comments, articles and vignettes with the
  [shared Markdown formatter](../technical-writing/references/markdown.md). For embedded R code, use
  the repository's formatter or the bundled Air helper. See
  [R Markdown editing](references/rmarkdown-editing.md) for code, reflow and math checks.
- When creating, reviewing, simplifying, or adding interactions to
  documentation figures, use [figure-style.md](references/figure-style.md) for
  semantic mappings, preservation, accessibility, and final-width review.
- Treat audit suggestions for new tutorials, comparison tables, examples, or
  plots as hypotheses rather than completion requirements. Require a named user
  task and a confirmed coverage gap, account for dataset, dependency,
  execution, plotting, and maintenance costs, and prefer a localized edit to an
  existing surface. Public-contract corrections remain completion work; stop
  when the quick start and specialist-document routing support the intended
  task, and defer speculative enrichment as a separate content project.
- Use `NEWS.md` for user-visible behavior, compatibility impact, or required action. Combine related
  changes around what an upgrader needs to know or do. Keep separate bullets for distinct
  consequences or actions. Omit internal CI, implementation, diagnostic, and maintenance details
  unless they affect users.
- When NEWS structure is material, validate the built and installed candidate
  with `utils::news()` using the boundary in
  [validation.md](references/validation.md).
- For user-visible behavior changes, search roxygen and generated help,
  `README*`, `NEWS*`, vignettes or articles, and relevant pkgdown navigation
  for affected names and contract wording. Classify matches as current public
  behavior, history, or internal detail; do not infer that removing an
  internal field removes a similarly named public control. Regenerate help and
  render each changed article against the updated package. Also render site-only
  articles that independently compute or assert the changed result, even when
  their source is unchanged.
- For NEWS chronology, current-contract writing, third-party media,
  backend-control documentation, reference values, or inspectable result
  objects, read
  [documentation-contracts.md](references/documentation-contracts.md).
- Establish help and namespace ownership from repository configuration and generated headers, per
  surface in mixed packages. Edit handwritten sources directly; regenerate roxygen-owned files from
  their source comments and keep generated changes with their source without unrelated churn.
- When regenerating documentation, follow the roxygen section in
  [pkgdown.md](references/pkgdown.md#roxygen) to classify source-path churn,
  generator metadata, and idempotence.
- Do not start package-wide roxygen markdown conversion during a narrow change.
  When enabling or auditing it, run
  `${HOME}/.agents/skills/r-docs-pkgdown/scripts/audit-roxygen-markdown.sh`,
  then follow [roxygen-markdown.md](references/roxygen-markdown.md).

## Exported API Renames

When exported functions, topics, aliases, or return names are renamed:

1. Edit owning sources and remove stale references, including handwritten help or namespace files.
2. For roxygen-owned surfaces, run `roxygen2::roxygenise()`, inspect additions/deletions, then run
   it a second time to confirm idempotence after topic or export churn.
3. Search for stale public names across `R/`, `tests/`, `vignettes/`,
   `README*`, `NEWS*`, `_pkgdown.yml`, `NAMESPACE`, and `man/`.
4. Run focused tests, examples, or documentation builds that exercise the
   renamed public API.

## pkgdown Workflow

Choose scaffolding by authority. For local-only setup, run
`usethis::use_pkgdown()` or copy the complete local feature bundle from a
reference repo. Run `usethis::use_pkgdown_github_pages()` only when remote
Pages and repository-homepage changes are explicitly authorized; it is not a
local-only scaffolding helper.

After any scaffolding helper:

1. Inspect all changes, especially `.github/workflows/pkgdown.yaml` and
   `_pkgdown.yml`.
2. Apply `$r-ci-hardening` whenever a pkgdown workflow is created or changed;
   keep generic workflow-hardening policy in that skill.
3. Verify remote GitHub Pages and repo homepage state when publishing matters.
4. Keep `_pkgdown.yml`, `DESCRIPTION` URL/config, `.Rbuildignore`,
   articles, and workflow in sync.
5. If pkgdown reports `Reference metadata not ok` with a topic missing from
   an explicit `_pkgdown.yml` `reference:` index, decide whether the exported
   topic is public. Add public topics to the index; mark non-public topics
   `@keywords internal` in roxygen and regenerate.
6. Run pkgdown and workflow checks.

See [pkgdown.md](references/pkgdown.md).

## Checks

When pkgdown generates Markdown alongside HTML (`llm-docs`), check a changed
passage in both files after an incremental article build. If the Markdown is stale,
rebuild it with `pkgdown::build_llm_docs()` and check the passage again.
If that command writes the article Markdown but fails to read the site's
`index.md` because the home page is missing, run `pkgdown::build_home()`,
then rerun `pkgdown::build_llm_docs()`.

To verify that article figures build from source, render into an empty temporary site and
check the image references there. Retained files can hide missing inputs. Before browser tests
of a single article with changed site scripts or stylesheets, refresh the site assets and
confirm the served files contain the changes. Rebuilding the article alone can leave old copies.

For reader-facing HTML, inspect the page in a browser at ordinary article and narrow mobile widths.
Confirm `window.innerWidth` in the article's own frame. Screenshot width can differ from the viewport.
Check body-text legibility and contrast. If `document.documentElement.scrollWidth` exceeds its
`clientWidth`, check which elements force the page to scroll horizontally. At ordinary width,
inspect code and captured output for avoidable internal scrolling. After typography or layout
changes, wait for typesetting and check whether displayed equations scroll inside their
containers even when the page fits. If a formula scrolls, compare the container's
`scrollWidth` and `clientWidth` with the previous rendering at the same viewport.

At mobile width, check that short examples still fit after formatting and that line breaks
leave identifiers readable without inserting apparent hyphens. Inherently wide content may
scroll inside its container. When readers need to compare images side by side, check that both
are visible together on load, even if the page itself fits. With enlarged text, check that
controls still show their full labels, including the ends of long options.
A successful build or static HTML check does not establish layout readability.

For static checks of already rendered article HTML, use the
[HTML inspection helper](references/validation.md#inspect-rendered-html).

```sh
Rscript -e 'roxygen2::roxygenise()'
Rscript -e 'pkgdown::build_site(new_process = FALSE)'
```

Choose generation, execution, link, and render checks for the changed surface.
The commands above assume a loadable package and writable caches. Before pushing, run the
repository's fast CI checks that cover the changed documents. If lint covers article code, run
the [configured lint command](../r-package-workflow/references/checks.md#formatting-and-lint)
even for an article-only change. Use the
[final package bundle](../r-package-workflow/references/checks.md#final-validation-bundles)
for package-wide documentation work or an explicit repository gate. For a fresh
or restricted article build, use
[validation.md](references/validation.md#fresh-temporary-library-article-builds).

When a pkgdown workflow changes, also run the required checks from
`$r-ci-hardening`.

Network-restricted environments may need approval for pkgdown external assets
or CRAN metadata.

# Editing R Markdown Articles

Use the [shared Markdown formatter](../../technical-writing/references/markdown.md) for article
prose. Use the project's R formatter for code. Roxygen follows the R source width, including `#'`
and indentation (typically 80 characters).

## R Code Formatting

Look in the formatting workflow for the repository command (for example,
`tools/format-rmd.sh --check`). If write mode formats the whole tree, run it in a temporary copy and
apply only the intended edits.

### Bundled fallback

Run the bundled helper on selected Rmd files or vignette directories:

```sh
python3 "${HOME}/.agents/skills/r-docs-pkgdown/scripts/format-rmd.py" --write vignettes
python3 "${HOME}/.agents/skills/r-docs-pkgdown/scripts/format-rmd.py" --check vignettes
```

It formats executable R chunks and plain fenced `r`/`R` examples with Air, including consistently
quoted fences. A synthetic `.R` path beside each article lets Air use its project configuration. The
helper requires identical parsed R expressions and leaves the code unevaluated. It preserves
surrounding prose, front matter, fences and options, and non-R blocks. Invalid input or failed
validation stops the batch before writing. Python 3, Air, and Rscript must be available on `PATH`.

If Air proposes inserting braces, review the affected chunk in a scratch copy. Even braces around
one expression can change what `quote()` or `body()` returns. To keep the parsed expressions intact,
format that article manually and run the helper separately on other articles. If the braces are an
intended source change, review and apply them explicitly before rerunning the helper.

`--check` exits 1 when formatting is needed; invalid or unsafe input and tool failures exit 2. Both
modes report residual long code and literal output lines; `--report-width` sets the advisory
character threshold (default 80). Width reports do not change the exit status. Review the residuals:
formatting source does not fix captured literal output or guarantee browser fit. Render changed
articles and inspect actual overflow at desktop and mobile widths as described in
[Checks](../SKILL.md#checks).

## Mechanical Reflow

Keep formatting-only changes distinguishable from wording, notation and executable changes.

Check YAML, tables, inline code, knitr headers, chunk bodies and math against the original. Exclude
code spans when comparing math so R's dollar operator stays out. If a soft break inside inline math
becomes a space, verify the rendered equation before accepting the change.

For a structural comparison, parse the actual dialect and normalize soft breaks to spaces. If
necessary, represent knitr headers as ordinary fenced R only in validation copies. Keep the original
headers and review editor-width settings separately from reflow.

## Mathematical Edits

Choose notation by mathematical role and the article's teaching task. Keep definitions and later
uses consistent across related passages. Preserve useful worked steps and align multi-line
derivations so readers can follow them.

When changing a buffer definition, displacement, sign, index or scaling convention, re-derive the
affected relationship rather than treating it as typography. Use small numerical checks where they
can distinguish competing formulas. Check necessary division conditions and any advertised special
case against the original update. These checks support the exercised identities, not a universal
notation style.

Compare each edited multiline equation in the rendered article with the intended expression, paying
particular attention to signs and operators at line breaks.

## Completion Evidence

Render each affected article and follow the [browser inspection checks](../SKILL.md#checks). A
successful render, parsed-tree comparison or MathML inspection does not establish visual
readability. If captures are blank or unavailable, report visual review as unverified rather than
inferring that the published page is blank.

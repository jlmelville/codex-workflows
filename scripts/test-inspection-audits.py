#!/usr/bin/env python3
"""Command-level regressions for inspection and validation helpers."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]
NOTEBOOK = REPO / 'skills/notebook-inspection/scripts/notebook_inspect.py'
ACTIONS = REPO / 'skills/github-actions-hardening/scripts/audit-actions.sh'
COMMENTS = ACTIONS.with_name('check-action-tag-comments.sh')
ROXYGEN = REPO / 'skills/r-docs-pkgdown/scripts/audit-roxygen-markdown.sh'
MARKDOWN = REPO / 'scripts/validate-markdown-references.rb'
CHECKOUT_SHA = '3d3c42e5aac5ba805825da76410c181273ba90b1'
WORKFLOW = '''name: test
on: push
permissions:
  contents: read
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - run: echo ok
'''
DEPENDABOT = '''version: 2
updates:
  - package-ecosystem: github-actions
    directory: /
    schedule:
      interval: weekly
    cooldown:
      default-days: 7
'''


class CommandTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='inspection-audits-')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        self.env = dict(os.environ, PATH=f'{self.bin}{os.pathsep}{os.environ["PATH"]}',
                        ZIZMOR_OFFLINE='true', XDG_CACHE_HOME=str(self.root / 'cache'))

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding='utf-8')
        return path

    def fake(self, name, body):
        path = self.write(f'bin/{name}', '#!/bin/bash\nset -eu\n' + body + '\n')
        path.chmod(0o755)

    def run_command(self, command, *args):
        return subprocess.run([str(command), *map(str, args)], cwd=self.root,
                              env=self.env, capture_output=True, text=True, timeout=30)

    def assert_status(self, result, expected):
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)

    def notebook(self, name='good.ipynb', value=None):
        if value is None:
            value = {'cells': [{'cell_type': 'code', 'source': ['needle'],
                                'outputs': [{'output_type': 'display_data', 'data': {
                                    'text/plain': 'readable', 'image/png': 'SECRET_IMAGE_DATA',
                                    'text/html': 'SECRET_HTML_DATA'}}]}]}
        return self.write(name, json.dumps(value))

    def inspect(self, *args):
        return self.run_command(sys.executable, NOTEBOOK, *args)

    def test_notebook_bad_targets_and_batch_continuation(self):
        good = self.notebook()
        wrong = self.write('wrong.txt', '{}')
        for target in ['missing-directory', 'missing.ipynb', wrong, self.bin]:
            # Directory arguments are only supported by stats/search.
            commands = ['cells', 'outputs', 'validate'] if target == self.bin else ['stats', 'cells', 'outputs', 'validate', 'search']
            for command in commands:
                with self.subTest(command=command, target=target):
                    options = [command, 'needle'] if command == 'search' else [command]
                    result = self.inspect(*options, target, good)
                    self.assert_status(result, 2)
                    self.assertIn(str(good), result.stdout)
                    self.assertIn(str(target), result.stderr)
                    self.assertNotIn('Traceback (most recent call last)', result.stderr)

    def test_notebook_shape_and_parse_failures_are_controlled(self):
        good = self.notebook()
        invalid = [[], 42, {}, {'cells': {}}, {'cells': [None]},
                   {'cells': [{'cell_type': 'code', 'source': [42]}]},
                   {'cells': [{'cell_type': 'code', 'source': '', 'outputs': {}}]},
                   {'cells': [{'cell_type': 'code', 'source': '', 'outputs': [None]}]},
                   {'cells': [{'cell_type': 'code', 'source': '', 'outputs': [{'data': []}]}]},
                   {'cells': [{'cell_type': 'code', 'source': '', 'outputs': [{'data': {'text/plain': [3]}}]}]}]
        bad = self.root / 'bad.ipynb'
        for value in invalid + ['MALFORMED_JSON']:
            bad.write_text('{' if value == 'MALFORMED_JSON' else json.dumps(value))
            for command in ['stats', 'cells', 'outputs', 'search']:
                with self.subTest(value=value, command=command):
                    options = [command, 'needle'] if command == 'search' else [command]
                    result = self.inspect(*options, bad, good)
                    self.assert_status(result, 2)
                    self.assertIn(str(good), result.stdout)
                    self.assertIn(str(bad), result.stderr)
                    self.assertNotIn('Traceback (most recent call last)', result.stderr)
        result = self.inspect('validate', bad, good)
        self.assert_status(result, 2)
        self.assertIn(f'{good}: valid JSON', result.stdout)

    def test_json_validation_does_not_claim_notebook_schema(self):
        for value in [[], 42, {}]:
            result = self.inspect('validate', self.notebook(value=value))
            self.assert_status(result, 0)
            self.assertIn('valid JSON', result.stdout)

    def test_notebook_rejects_bare_nonfinite_numbers(self):
        good = self.notebook(value={'cells': [], 'metadata': {'values': [
            'NaN', 'Infinity', '-Infinity', -3, 0.25, 1e30]}})
        for token in ('NaN', 'Infinity', '-Infinity'):
            bad = self.write('bad.ipynb', '{"cells": [], "metadata": {"value": ' + token + '}}')
            for command in ('validate', 'stats'):
                with self.subTest(token=token, command=command):
                    result = self.inspect(command, bad, good)
                    self.assert_status(result, 2)
                    self.assertIn(token, result.stderr)
                    self.assertNotIn(str(bad), result.stdout)
                    self.assertIn(str(good), result.stdout)

    def test_cell_types_stats_and_recursive_search(self):
        good = self.notebook('nested/good.ipynb', {'cells': [
            {'cell_type': 'markdown', 'source': ['alpha notes\n']},
            {'cell_type': 'code', 'source': 'needle', 'outputs': []},
        ]})
        result = self.inspect('stats', self.root / 'nested')
        self.assert_status(result, 0)
        self.assertIn('cells=2\tcode=1\tcode_with_outputs=0\toutputs=0', result.stdout)
        self.assert_status(self.inspect('search', 'alpha', good), 1)
        for command in [('cells', '--type', 'all'), ('search', '--type', 'all', 'alpha')]:
            result = self.inspect(*command, good)
            self.assert_status(result, 0)
            self.assertIn('alpha notes', result.stdout)
        self.write('nested/bad.ipynb', '{')
        result = self.inspect('search', '--type', 'all', 'alpha', self.root)
        self.assert_status(result, 2)
        self.assertIn('alpha notes', result.stdout)
        self.assertIn('bad.ipynb', result.stderr)

    def test_inline_images_are_abbreviated_only_for_display(self):
        payload = 'aB+/' * 16384 + 'MQ=='
        source = f'![plot](data:image/png;base64,{payload}) after the plot'
        book = self.notebook(value={'cells': [
            {'cell_type': 'markdown', 'source': [source[:50], source[50:]]},
            {'cell_type': 'code', 'source': 'label = "data:text/plain;base64,SGk="'},
        ]})
        for command in [('cells',), ('search', 'after the plot'), ('search', 'aB+/aB+/')]:
            with self.subTest(command=command):
                result = self.inspect(*command, '--type', 'markdown', book)
                self.assert_status(result, 0)
                self.assertEqual(result.stdout.splitlines()[-1],
                                 '![plot](data:image/png;base64,[image data omitted]) after the plot')
                full = self.inspect(*command, '--type', 'markdown', '--full-source', book)
                self.assert_status(full, 0)
                self.assertIn(source, full.stdout)
        self.assert_status(self.inspect('search', '--type', 'all', 'image data omitted', book), 1)
        result = self.inspect('cells', '--type', 'all', book)
        self.assert_status(result, 0)
        self.assertIn('data:text/plain;base64,SGk=', result.stdout)

    def test_wrapped_inline_images_preserve_surrounding_text(self):
        source = ('<img src="data:image/png;base64,aB+/\ndGFpbA==\n"> after the plot\n'
                  '![plot](data:image/png;base64,\n  aB+/\n  ZW5k) caption\n'
                  'data:image/png;base64,AAAA\nOverview')
        expected = ('<img src="data:image/png;base64,[image data omitted]"> after the plot\n'
                    '![plot](data:image/png;base64,[image data omitted]) caption\n'
                    'data:image/png;base64,[image data omitted]\nOverview')
        book = self.notebook(value={'cells': [
            {'cell_type': 'markdown', 'source': source.splitlines(keepends=True)},
        ]})
        for command in [('cells',), ('search', 'dGFpbA==')]:
            with self.subTest(command=command):
                result = self.inspect(*command, '--type', 'markdown', book)
                self.assert_status(result, 0)
                self.assertIn(expected, result.stdout)
                full = self.inspect(*command, '--type', 'markdown', '--full-source', book)
                self.assert_status(full, 0)
                self.assertIn(source, full.stdout)

    def test_recursive_search_and_stats_skip_checkpoints(self):
        current = self.notebook('nested/active.ipynb')
        checkpoint = self.notebook('nested/.ipynb_checkpoints/active-checkpoint.ipynb', {
            'cells': [{'cell_type': 'code', 'source': 'retired_symbol'}],
        })
        self.assert_status(self.inspect('search', 'retired_symbol', self.root), 1)
        result = self.inspect('stats', self.root)
        self.assert_status(result, 0)
        self.assertIn(str(current), result.stdout)
        self.assertNotIn(str(checkpoint), result.stdout)
        self.assert_status(self.inspect('search', 'retired_symbol', checkpoint), 0)

    def test_search_miss_empty_directory_and_partial_match_status(self):
        good = self.notebook()
        self.assert_status(self.inspect('search', 'absent', good), 1)
        self.assert_status(self.inspect('search', 'needle', good), 0)
        self.assert_status(self.inspect('search', 'needle', good, 'missing'), 2)
        empty = self.root / 'empty'
        empty.mkdir()
        for command, expected in [('stats', 0), ('search', 1)]:
            options = [command, 'needle'] if command == 'search' else [command]
            result = self.inspect(*options, empty)
            self.assert_status(result, expected)
            self.assertIn('no notebooks found', result.stderr)

    def test_notebook_help_and_invalid_limit(self):
        self.assert_status(self.inspect('--help'), 0)
        result = self.inspect('outputs', '--limit', '0', self.notebook())
        self.assert_status(result, 2)
        self.assertEqual(result.stdout, '')
        self.assertIn('must be a positive integer', result.stderr)

    def test_mixed_mime_output_discloses_omissions_without_payload(self):
        result = self.inspect('outputs', '--limit', '4', self.notebook())
        self.assert_status(result, 0)
        for expected in ['read', 'truncated to 4 characters', 'image/png', 'text/html']:
            self.assertIn(expected, result.stdout)
        self.assertNotIn('SECRET_', result.stdout)

    def test_outputs_abbreviate_inline_images_before_truncating_text(self):
        image = '![plot](data:image/png;base64,' + 'aB+/' * 1024 + ') caption'
        book = self.notebook(value={'cells': [{'cell_type': 'code', 'source': '', 'outputs': [
            {'output_type': 'display_data', 'data': {'text/markdown': image}},
            {'output_type': 'stream', 'text': 'x' * 80},
        ]}]})
        result = self.inspect('outputs', '--limit', '64', book)
        self.assert_status(result, 0)
        self.assertIn('![plot](data:image/png;base64,[image data omitted]) caption', result.stdout)
        self.assertNotIn('aB+/', result.stdout)
        self.assertIn('x' * 64 + '\n[truncated to 64 characters]', result.stdout)
        self.assertEqual(result.stdout.count('[truncated'), 1)

    def test_roxygen_failed_discovery_and_legitimate_empty_population(self):
        (self.root / 'R').mkdir()
        result = self.run_command('/bin/bash', ROXYGEN, '--odd-backticks')
        self.assert_status(result, 0)
        self.assertIn('No R source files found', result.stdout)
        self.write('R/present.R', "#' A known-present source\nx <- 1\n")
        self.fake('find', 'printf "R/present.R\\0"\necho "injected find failure" >&2\nexit 37')
        result = self.run_command('/bin/bash', ROXYGEN, '--odd-backticks')
        self.assert_status(result, 1)
        self.assertIn('injected find failure', result.stderr)
        self.assertNotIn('No R source files found', result.stdout)
        self.assertNotIn('No odd roxygen backtick', result.stdout)

    def test_markdown_links_require_anchors_outside_fenced_examples(self):
        for example in ('```md\n## Publish\n```\n',
                        '  ~~~html\n<a id="publish"></a>\n  ~~~~\n',
                        '````md\n```\n## Publish\n```\n````\n'):
            with self.subTest(example=example):
                readme = self.write('README.md', '[Publish instructions](#publish)\n\n' + example)
                result = self.run_command(MARKDOWN, self.root)
                self.assert_status(result, 1)
                self.assertIn('markdown link fragment not found: #publish', result.stderr)

                readme.write_text(readme.read_text() + '\n## Publish\n')
                self.assert_status(self.run_command(MARKDOWN, self.root), 0)

        self.write('README.md', '[Publish instructions](#publish)\n\n<a id="publish"></a>\n')
        self.assert_status(self.run_command(MARKDOWN, self.root), 0)

    def workflow(self):
        return self.write('.github/workflows/test.yml', WORKFLOW)

    def fake_scanners(self):
        self.fake('actionlint', 'exit 0')
        self.fake('zizmor', 'printf "%s\\n" "$@" > scanner-args')

    def isolate_actions_tools(self):
        for name in ['bash', 'dirname', 'mktemp', 'find', 'grep', 'sed', 'cat', 'rm']:
            (self.bin / name).symlink_to(shutil.which(name))
        self.env['PATH'] = str(self.bin)

    def fake_uvx_failure(self, message, ready):
        self.env['FAKE_UVX_MESSAGE'] = message
        self.env['FAKE_UVX_READY'] = str(ready).lower()
        self.fake('uvx', '''for arg in "$@"; do
  if [[ "$arg" == --version && "$FAKE_UVX_READY" == true ]]; then
    echo 'zizmor 1.0.0'
    exit 0
  fi
done
printf '%s' "$FAKE_UVX_MESSAGE" >&2
exit 14''')

    def test_actions_uvx_findings_require_failure_regardless_of_output(self):
        self.isolate_actions_tools()
        self.fake('actionlint', 'exit 0')
        self.workflow()
        for ci in ['false', 'true']:
            self.env['CI'] = ci
            for flags in [[], ['--quiet']]:
                for message in ['pypi.yml: template-injection', 'dns.yml: finding', '']:
                    self.fake_uvx_failure(message, ready=True)
                    result = self.run_command('/bin/bash', ACTIONS, *flags)
                    self.assert_status(result, 1)
                    self.assertIn(message, result.stderr)
                    self.assertIn('zizmor reported issues', result.stderr)
                    self.assertNotIn('network/tool download failure', result.stderr)
                    self.assertNotIn('completed', result.stdout)
                    self.assertNotIn('incomplete', result.stdout)

    def test_actions_unavailable_uvx_is_advisory_only_outside_ci(self):
        self.isolate_actions_tools()
        self.fake('actionlint', 'exit 0')
        self.workflow()
        for ci in ['false', 'true']:
            self.env['CI'] = ci
            for flags in [[], ['--quiet']]:
                for message in ['error: failed to download zizmor from pypi', '']:
                    self.fake_uvx_failure(message, ready=False)
                    result = self.run_command('/bin/bash', ACTIONS, *flags)
                    self.assert_status(result, 1 if ci == 'true' else 0)
                    self.assertIn(message, result.stderr)
                    self.assertIn('uvx could not', result.stderr)
                    self.assertNotIn('zizmor reported issues', result.stderr)
                    self.assertNotIn('completed', result.stdout)
                    if ci == 'false':
                        self.assertIn('audit incomplete', result.stdout)

    def test_actions_absent_tools_report_partial_local_audit(self):
        self.isolate_actions_tools()
        self.workflow()
        for tool in ['actionlint', 'zizmor']:
            self.fake_scanners()
            (self.bin / tool).unlink()
            for ci in ['false', 'true']:
                self.env['CI'] = ci
                for flags in [[], ['--quiet']]:
                    result = self.run_command('/bin/bash', ACTIONS, *flags)
                    self.assert_status(result, 1 if ci == 'true' else 0)
                    self.assertIn('skipped', result.stderr)
                    self.assertNotIn('completed', result.stdout)
                    if ci == 'false':
                        self.assertIn('audit incomplete', result.stdout)

    def test_actions_missing_bundled_checker_is_fatal(self):
        self.isolate_actions_tools()
        self.fake_scanners()
        self.workflow()
        copied = self.root / 'skills/github-actions-hardening/scripts/audit-actions.sh'
        copied.parent.mkdir(parents=True)
        shutil.copy2(ACTIONS, copied)
        for ci in ['false', 'true']:
            self.env['CI'] = ci
            for flags in [[], ['--quiet']]:
                result = self.run_command('/bin/bash', copied, *flags)
                self.assert_status(result, 1)
                self.assertIn('action pin comment check is required', result.stderr)
                self.assertNotIn('completed', result.stdout)

    def test_actions_failed_discovery_reaches_complete_command_status(self):
        self.workflow()
        self.fake_scanners()
        self.fake('find', 'printf ".github/workflows/test.yml\\0"\necho "injected find failure" >&2\nexit 37')
        for script in [ACTIONS, COMMENTS]:
            with self.subTest(script=script):
                result = self.run_command('/bin/bash', script, '--quiet', '.github/workflows')
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('injected find failure', result.stderr)
                self.assertIn('discovery failed', result.stderr)
                self.assertNotIn('completed', result.stdout)

    def test_actions_audit_accepts_quoted_pins_and_rejects_quoted_tags(self):
        self.fake_scanners()
        for quote in ['', "'", '"']:
            for ref, expected in [(CHECKOUT_SHA, 0), ('v7.0.1', 1)]:
                with self.subTest(quote=quote, ref=ref):
                    step = (f'      - uses: {quote}actions/checkout@{ref}{quote} # v7.0.1\n'
                            '        with:\n'
                            '          persist-credentials: false\n')
                    self.write('.github/workflows/test.yml', WORKFLOW.replace('      - run: echo ok\n', step))
                    result = self.run_command('/bin/bash', ACTIONS, '--quiet')
                    self.assert_status(result, expected)
                    if expected == 1:
                        self.assertIn('full commit SHA', result.stderr)
                        self.assertNotIn('completed', result.stdout)

    def test_composite_action_pin_check_targets_metadata_directly(self):
        for ref, comment, expected in [(CHECKOUT_SHA, ' # v7.0.1', 0), (CHECKOUT_SHA, '', 1),
                                       ('v7.0.1', ' # v7.0.1', 1)]:
            with self.subTest(ref=ref, comment=comment):
                action = self.write('.github/actions/setup/action.yml',
                                    'name: setup\ndescription: Set up\nruns:\n  using: composite\n'
                                    f'  steps:\n    - uses: actions/checkout@{ref}{comment}\n')
                result = self.run_command(COMMENTS, '--quiet', '--require-sha',
                                          '--require-inline-tag', action)
                self.assert_status(result, expected)
                if expected:
                    self.assertIn(str(action), result.stderr)

    def test_actionlint_uses_config_from_export_without_git_metadata(self):
        self.assertIsNotNone(shutil.which('actionlint'), 'installed actionlint required for boundary test')
        self.fake('zizmor', 'exit 0')
        workflow = self.write('merge export/.github/workflows/test.yml',
                              WORKFLOW.replace('ubuntu-latest', 'project-runner'))
        for extension in ['yaml', 'yml']:
            with self.subTest(extension=extension):
                config = self.write(f'merge export/.github/actionlint.{extension}',
                                    'self-hosted-runner:\n  labels: [project-runner]\n')
                self.assert_status(self.run_command('/bin/bash', ACTIONS, '--quiet', workflow.parent), 0)
                config.unlink()
        result = self.run_command('/bin/bash', ACTIONS, '--quiet', workflow.parent)
        self.assert_status(result, 1)
        self.assertIn('runner-label', result.stdout + result.stderr)

    def test_real_zizmor_checks_credentials_for_each_checkout_step(self):
        self.assertIsNotNone(shutil.which('zizmor'), 'installed zizmor required for boundary test')
        self.fake('actionlint', 'exit 0')
        checkout = f'      - uses: actions/checkout@{CHECKOUT_SHA} # v7.0.1\n'
        protected_checkout = checkout + '        with:\n          persist-credentials: false\n'
        for first in [protected_checkout, checkout]:
            with self.subTest(first_checkout_protected=first == protected_checkout):
                self.write('.github/workflows/test.yml',
                           WORKFLOW.replace('      - run: echo ok\n', first + protected_checkout))
                result = self.run_command('/bin/bash', ACTIONS, '--quiet')
                self.assert_status(result, 0 if first == protected_checkout else 1)
                if first == checkout:
                    self.assertIn('artipacked', result.stderr)
                    self.assertNotIn('completed', result.stdout)

    def test_actions_scanner_targets_include_dependabot_without_workflows(self):
        self.fake_scanners()
        self.workflow()
        for extension in ['yml', 'yaml']:
            config = self.write(f'.github/dependabot.{extension}', DEPENDABOT)
            for workflows in [True, False]:
                with self.subTest(extension=extension, workflows=workflows):
                    result = self.run_command('/bin/bash', ACTIONS, '--quiet')
                    self.assert_status(result, 0)
                    args = (self.root / 'scanner-args').read_text().splitlines()
                    self.assertIn('--collect=workflows,dependabot', args)
                    self.assertIn('--strict-collection', args)
                    self.assertIn(f'.github/dependabot.{extension}', args)
                    self.assertEqual('.github/workflows' in args, workflows)
                shutil.rmtree(self.root / '.github/workflows', ignore_errors=True)
            config.unlink()
            self.workflow()

    def test_real_zizmor_accepts_valid_targets_and_rejects_malformed_config(self):
        self.assertIsNotNone(shutil.which('zizmor'), 'installed zizmor required for boundary test')
        self.fake('actionlint', 'exit 0')
        self.workflow()
        self.assert_status(self.run_command('/bin/bash', ACTIONS, '--quiet'), 0)
        config = self.write('.github/dependabot.yml', DEPENDABOT)
        for workflows in [True, False]:
            with self.subTest(workflows=workflows):
                config.write_text(DEPENDABOT)
                self.assert_status(self.run_command('/bin/bash', ACTIONS, '--quiet', '.github/workflows'), 0)
                config.write_text('version: 2\nupdates: [\n')
                result = self.run_command('/bin/bash', ACTIONS, '--quiet', '.github/workflows')
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('dependabot', result.stderr.lower())
                self.assertNotIn('completed', result.stdout)
            shutil.rmtree(self.root / '.github/workflows', ignore_errors=True)
        # The absent workflow directory can be supplied as an absolute target too.
        config.write_text(DEPENDABOT)
        self.assert_status(self.run_command('/bin/bash', ACTIONS, '--quiet', self.root / '.github/workflows'), 0)
        config.unlink()
        malformed_workflow = self.workflow()
        malformed_workflow.write_text('jobs: [')
        result = self.run_command('/bin/bash', ACTIONS, '--quiet')
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn('completed', result.stdout)

    def test_dependabot_cannot_mask_a_misspelled_workflow_directory(self):
        self.fake_scanners()
        self.write('.github/dependabot.yml', DEPENDABOT)
        result = self.run_command('/bin/bash', ACTIONS, '--quiet', '.github/workflwos')
        self.assert_status(result, 2)
        self.assertIn('.github/workflwos', result.stderr)
        self.assertNotIn('completed', result.stdout)
        self.assertFalse((self.root / 'scanner-args').exists())

    def test_actions_empty_population_and_invalid_explicit_target(self):
        self.fake_scanners()
        result = self.run_command('/bin/bash', ACTIONS, '--quiet')
        self.assert_status(result, 0)
        self.assertIn('no workflow YAML or Dependabot configuration', result.stderr)
        self.assertFalse((self.root / 'scanner-args').exists())
        self.assert_status(self.run_command('/bin/bash', ACTIONS, 'misspelled-directory'), 2)
        (self.root / '.github/workflows').mkdir(parents=True)
        result = self.run_command('/bin/bash', ACTIONS, '--quiet')
        self.assert_status(result, 0)
        self.assertFalse((self.root / 'scanner-args').exists())


if __name__ == '__main__':
    unittest.main()

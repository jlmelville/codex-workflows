#!/usr/bin/env python3
"""Exercise validation entry points with failed or unusual file discovery."""

import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


REPO = Path(__file__).resolve().parents[1]


class ValidationDiscoveryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='validation-discovery-')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.repo = self.root / 'repo'
        self.bin = self.root / 'bin'
        self.scratch = self.root / 'tmp'
        for directory in (self.repo / 'scripts', self.repo / 'skills', self.bin, self.scratch):
            directory.mkdir(parents=True, exist_ok=True)
        shutil.copy2(REPO / '.ruby-version', self.repo / '.ruby-version')
        self.version = (self.repo / '.ruby-version').read_text().strip()
        self.bash = '/bin/bash' if sys.platform == 'darwin' else shutil.which('bash')
        self.injection = self.root / 'injected'
        self.consumed = self.root / 'consumed'
        self.env = dict(os.environ, PATH=f'{self.bin}{os.pathsep}{os.environ["PATH"]}',
                        TMPDIR=str(self.scratch), DISCOVERY_INJECTION=str(self.injection),
                        DISCOVERY_CONSUMED=str(self.consumed),
                        DISCOVERY_REAL_BASH=self.bash,
                        DISCOVERY_REAL_FIND=shutil.which('find'))
        find = self.bin / 'find'
        find.write_text(f'#!{sys.executable}\n' + '''import os
from pathlib import Path
import sys

args = sys.argv[1:]
stage = 'runtime' if '-perm' in args else next(
    (label for pattern, label in [('*.sh', 'shell'), ('*/scripts/*.py', 'Python'),
                                  ('*/scripts/*.rb', 'Ruby'), ('*/scripts/*.R', 'R')]
     if pattern in args), '')
if stage and stage == os.environ.get('DISCOVERY_FAIL_STAGE'):
    Path(os.environ['DISCOVERY_INJECTION']).write_text(stage)
    if os.environ['DISCOVERY_FAIL_MODE'] == 'partial':
        sys.stdout.buffer.write(os.fsencode(os.environ['DISCOVERY_PARTIAL_PATH']) + b'\\0')
    sys.stderr.write('injected discovery failure\\n')
    sys.exit(7)
real = os.environ['DISCOVERY_REAL_FIND']
os.execv(real, [real, *args])
''')
        find.chmod(0o755)

    def write(self, relative, content, executable=False):
        path = self.repo / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        if executable:
            path.chmod(0o755)
        return path

    def invoke(self, name, *args):
        return subprocess.run([self.bash, str(self.repo / 'scripts' / name), *args],
                              cwd=self.repo, env=self.env, capture_output=True,
                              text=True, timeout=30)

    def runtime_fixture(self):
        shutil.copy2(REPO / 'scripts/check-ruby-runtime.sh', self.repo / 'scripts')
        return self.write('scripts/good\nhelper.rb',
                          f'#!/usr/bin/env -S RBENV_VERSION={self.version} ruby\n'
                          'required_ruby_engine = "ruby"\n'
                          f'required_ruby_version = "{self.version}"\n'
                          'unless required_ruby_engine == RUBY_ENGINE && '
                          'required_ruby_version == RUBY_VERSION\nend\n', True)

    def validator_fixture(self):
        shutil.copy2(REPO / 'scripts/validate-skills.sh', self.repo / 'scripts')
        # These checks precede discovery and are outside this fixture's contract.
        for name in ('check-ruby-runtime.sh', 'check-ci-tool-parity.sh'):
            self.write('scripts/' + name, '#!/bin/sh\nexit 0\n', True)
        for name in ('validate-skill-metadata.rb', 'validate-markdown-references.rb'):
            self.write('scripts/' + name, '#!/usr/bin/env ruby\nexit 0\n', True)
        self.write('skills/r-performance-workflow/scripts/subprocess-evidence.py',
                   'def check_process_inspection():\n    pass\n')
        paths = {'shell': self.write('scripts/space\nname.sh', '#!/bin/sh\nexit 0\n', True),
                 'Python': self.write('skills/example/scripts/example.py', 'pass\n'),
                 'Ruby': self.write('skills/example/scripts/example.rb', 'puts "ok"\n'),
                 'R': self.write('skills/example/scripts/example.R', 'invisible(NULL)\n')}
        consumer = self.bin / 'bash'
        consumer.write_text('#!/bin/sh\n'
                            'if [ "$1" = "-n" ]; then\n'
                            '  printf "%s\\0" "$@" >>"$DISCOVERY_CONSUMED"\n'
                            'fi\n'
                            'exec "$DISCOVERY_REAL_BASH" "$@"\n')
        consumer.chmod(0o755)
        return paths

    def inject(self, stage, mode, partial_path):
        self.injection.unlink(missing_ok=True)
        self.consumed.unlink(missing_ok=True)
        self.env.update(DISCOVERY_FAIL_STAGE=stage, DISCOVERY_FAIL_MODE=mode,
                        DISCOVERY_PARTIAL_PATH=str(partial_path))

    def test_smoke_runner_includes_each_suite_once_and_reports_failures(self):
        runner = 'smoke-test-skill-scripts.sh'
        shutil.copy2(REPO / 'scripts' / runner, self.repo / 'scripts')
        suites = [path.parent.name for path in (REPO / 'tests').glob('*/smoke.sh')]
        self.assertTrue(suites)
        for name in suites:
            self.write(f'tests/{name}/smoke.sh', f'#!/bin/sh\necho "{name}"\n', True)

        result = self.invoke(runner)
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = result.stdout.splitlines()
        self.assertEqual(lines.pop(), 'Skill script smoke tests passed.')
        self.assertCountEqual(lines, suites)

        failed = lines[0]
        self.write(f'tests/{failed}/smoke.sh', '#!/bin/sh\necho injected >&2\nexit 7\n', True)
        result = self.invoke(runner)
        self.assertEqual(result.returncode, 7)
        self.assertEqual(result.stdout, '')
        self.assertIn('injected', result.stderr)
        self.assertIn(f'Skill smoke suite failed: {failed}', result.stderr)

    def test_runtime_accepts_complete_inventory_and_rejects_bad_helper(self):
        self.runtime_fixture()
        good = self.invoke('check-ruby-runtime.sh', '--quiet')
        self.assertEqual(good.returncode, 0, good.stdout + good.stderr)
        self.assertEqual(good.stdout, '')
        self.write('scripts/bad.rb', '#!/usr/bin/env ruby\nputs "unguarded"\n', True)
        bad = self.invoke('check-ruby-runtime.sh', '--quiet')
        self.assertNotEqual(bad.returncode, 0)
        self.assertIn('expected shebang', bad.stderr)
        self.assertEqual(list(self.scratch.iterdir()), [])

    def test_runtime_rejects_empty_and_partial_failed_inventory(self):
        good = self.runtime_fixture()
        self.write('scripts/bad.rb', '#!/usr/bin/env ruby\nputs "unguarded"\n', True)
        for mode in ('empty', 'partial'):
            for args in ((), ('--quiet',)):
                with self.subTest(mode=mode, args=args):
                    self.inject('runtime', mode, good)
                    result = self.invoke('check-ruby-runtime.sh', *args)
                    self.assertEqual(self.injection.read_text(), 'runtime')
                    self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertIn('injected discovery failure', result.stderr)
                    self.assertIn('could not discover executable Ruby programs', result.stderr)
                    self.assertNotIn('Ruby runtime policy passed', result.stdout)
                    self.assertEqual(list(self.scratch.iterdir()), [])

    def test_validator_rejects_failed_inventory_before_consuming_any_list(self):
        paths = self.validator_fixture()
        for stage, path in paths.items():
            for mode in ('empty', 'partial'):
                with self.subTest(stage=stage, mode=mode):
                    self.inject(stage, mode, path)
                    result = self.invoke('validate-skills.sh')
                    self.assertEqual(self.injection.read_text(), stage)
                    self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertIn('injected discovery failure', result.stderr)
                    self.assertIn(f'could not discover {stage} files', result.stderr)
                    self.assertFalse(self.consumed.exists(), result.stdout + result.stderr)
                    self.assertEqual(list(self.scratch.iterdir()), [])

    def test_validator_preserves_discovered_filename_boundaries(self):
        paths = self.validator_fixture()
        sentinel = self.scratch / 'unrelated'
        sentinel.write_text('preserve this sibling')
        self.invoke('validate-skills.sh')
        # Later checks are absent from this fixture; inspect only the syntax consumer.
        arguments = self.consumed.read_bytes().split(b'\0')
        self.assertIn(os.fsencode(paths['shell']), arguments)
        self.assertEqual(list(self.scratch.iterdir()), [sentinel])
        self.assertEqual(sentinel.read_text(), 'preserve this sibling')

    def test_validator_checks_maintained_shell_scripts_and_skips_scratch(self):
        self.validator_fixture()
        bash4_script = '#!/bin/bash\nreadarray -t rows < /dev/null\nprintf "%s" "${#rows[@]}"\n'
        scratch_scripts = [self.write(f'{directory}/scratch.sh', bash4_script)
                           for directory in ('tmp', '.tmp')]
        maintained_scripts = [self.write(name, bash4_script, True)
                              for name in ('scripts/maintained.sh', 'tests/example/smoke.sh')]

        result = self.invoke('validate-skills.sh')
        self.assertNotEqual(result.returncode, 0)
        arguments = self.consumed.read_bytes().split(b'\0')
        for maintained_script in maintained_scripts:
            self.assertIn(f'{maintained_script}:2: avoid Bash 4-only readarray', result.stderr)
            self.assertIn(os.fsencode(maintained_script), arguments)
        for scratch_script in scratch_scripts:
            self.assertNotIn(os.fsencode(scratch_script), arguments)
            self.assertNotIn(str(scratch_script), result.stderr)

    def test_validator_checks_maintained_ruby_scripts_and_skips_scratch(self):
        self.validator_fixture()
        broken_ruby = 'def incomplete(\n'
        scratch_scripts = [f'{directory}/scripts/scratch.rb' for directory in ('tmp', '.tmp')]
        for scratch_script in scratch_scripts:
            self.write(scratch_script, broken_ruby)
        self.write('scripts/maintained.rb', broken_ruby)

        result = self.invoke('validate-skills.sh')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('scripts/maintained.rb:1: syntax error', result.stderr)
        for scratch_script in scratch_scripts:
            self.assertNotIn(scratch_script, result.stderr)

    def test_validator_replays_each_sequential_failure(self):
        self.validator_fixture()
        failures = [('validate-skill-metadata.rb', 'DISCOVERY_FIRST_FAILURE', 'metadata failed'),
                    ('validate-markdown-references.rb', 'DISCOVERY_SECOND_FAILURE', 'references failed')]
        for name, variable, message in failures:
            self.env[variable] = message
            self.write('scripts/' + name,
                       f'#!/usr/bin/env ruby\nwarn ENV.fetch("{variable}")\nexit 1\n', True)
        result = self.invoke('validate-skills.sh')
        self.assertNotEqual(result.returncode, 0)
        messages = [message for _, _, message in failures]
        for message in messages:
            self.assertEqual(result.stderr.count(message), 1, result.stderr)
        self.assertLess(result.stderr.index(messages[0]), result.stderr.index(messages[1]))
        self.assertEqual(list(self.scratch.iterdir()), [])

    def test_failed_bundler_precheck_skips_lint_and_continues_validation(self):
        self.validator_fixture()
        bundler = self.bin / 'bundle'
        bundler.write_text('#!/bin/sh\necho "locked bundle unavailable" >&2\nexit 1\n')
        bundler.chmod(0o755)
        for name in ('smoke-test-skill-scripts.sh', 'smoke-test-installer.sh',
                     'smoke-test-skill-drift.sh', 'test-validation-discovery.py'):
            self.write('scripts/' + name, '#!/bin/sh\nexit 0\n', True)
        self.write('scripts/audit-skill-drift.rb',
                   '#!/usr/bin/env ruby\nFile.write(ENV.fetch("DISCOVERY_INJECTION"), "ran")\n', True)

        result = self.invoke('validate-skills.sh')
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stderr.strip(), 'locked bundle unavailable')
        self.assertTrue(self.injection.exists(), 'later drift audit did not run')


if __name__ == '__main__':
    unittest.main()

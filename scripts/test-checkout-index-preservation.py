#!/usr/bin/env python3
"""Exercise the checkout helper's inspect command against disposable indexes."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / 'skills/dependabot-pr-maintenance/scripts/checkout-state.py'


class IndexPreservationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='checkout-index-preservation-')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        # Never inherit a caller's Git directory, index, or configuration overrides.
        self.env = {key: value for key, value in os.environ.items()
                    if not key.startswith('GIT_')}
        self.env.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM='1',
                        LC_ALL='C', HOME=str(self.root), XDG_CONFIG_HOME=str(self.root))

    def run_fixture_command(self, command, env):
        result = subprocess.run(command, cwd=self.root, env=env,
                                capture_output=True, timeout=15)
        self.assertEqual(result.returncode, 0,
                         f'{command!r}\n{result.stdout!r}\n{result.stderr!r}')
        return result.stdout

    def git(self, repo, *args):
        # Fixture construction and observation use their own protected commands.
        return self.run_fixture_command(
            ['git', '-c', 'diff.autoRefreshIndex=false',
             '-c', f'core.hooksPath={os.devnull}', '-c', 'commit.gpgsign=false',
             '-C', str(repo), *args],
            dict(self.env, GIT_OPTIONAL_LOCKS='0'),
        )

    def inspect_checkout(self, repo, *args, status=0):
        result = subprocess.run(
            [sys.executable, str(SCRIPT), 'inspect', str(repo), *args],
            env=dict(self.env, GIT_DIR='/absent', GIT_INDEX_FILE='/absent'),
            cwd=self.root, capture_output=True, timeout=15,
        )
        self.assertEqual(result.returncode, status, result.stderr)
        if status:
            self.assertFalse(result.stdout)
            self.assertNotIn(b'Traceback', result.stderr)
            return result.stderr
        return result.stdout

    def checkout(self, linked):
        base = self.root / 'main checkout'
        base.mkdir()
        self.git(base, 'init', '--quiet')
        self.git(base, 'config', 'diff.autoRefreshIndex', 'true')
        for name in ('clean.txt', 'dirty.txt', 'staged.txt'):
            (base / name).write_text('committed\n', encoding='utf-8')
        self.git(base, 'add', '--all')
        self.git(base, '-c', 'user.name=Fixture',
                 '-c', 'user.email=fixture@example.invalid',
                 'commit', '--quiet', '-m', 'fixture')
        self.git(base, 'remote', 'add', 'origin', 'https://example.invalid/project.git')
        (base / 'dirty.txt').write_text('earlier work\n')
        self.git(base, '-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.invalid',
                 'stash', 'push', '--quiet')
        repo = base
        if linked:
            repo = self.root / 'linked checkout'
            self.git(base, 'worktree', 'add', '--detach', '--quiet', str(repo), 'HEAD')
            self.assertTrue((repo / '.git').is_file())
        (repo / 'staged.txt').write_text('staged change\n', encoding='utf-8')
        self.git(repo, 'add', 'staged.txt')
        (repo / 'staged.txt').write_text('additional unstaged change\n', encoding='utf-8')
        (repo / 'dirty.txt').write_text('unstaged change\n', encoding='utf-8')
        (repo / 'untracked.txt').write_text('untracked work\n', encoding='utf-8')
        # A content-clean file with stale stat data makes diff refresh the index.
        clean = repo / 'clean.txt'
        stat = clean.stat()
        os.utime(clean, ns=(stat.st_atime_ns, stat.st_mtime_ns - 5_000_000_000))
        index = Path(os.fsdecode(self.git(repo, 'rev-parse', '--git-path', 'index')).strip())
        if not index.is_absolute():
            index = repo / index
        if linked:
            self.assertNotEqual(index.parent, repo / '.git')
        return repo, index

    def state(self, repo):
        return {
            'staged': self.git(repo, 'ls-files', '--stage', '-z'),
            'status': self.git(repo, 'status', '--porcelain=v1', '--untracked-files=all'),
            'head': self.git(repo, 'rev-parse', 'HEAD'),
            'refs': self.git(repo, 'for-each-ref', '--format=%(refname) %(objectname)'),
            'stashes': self.git(repo, 'stash', 'list'),
            'config': self.git(repo, 'config', '--local', '--list'),
            'files': {path.name: path.read_bytes() for path in repo.iterdir()
                      if path.is_file() and path.name != '.git'},
        }

    def assert_preserved(self, linked):
        repo, index = self.checkout(linked)
        before = self.state(repo)
        self.assertEqual(before['status'],
                         b' M dirty.txt\nMM staged.txt\n?? untracked.txt\n')
        index_before = index.read_bytes()
        expected = {
            'index': self.git(repo, 'rev-parse', '--git-path', 'index'),
            'status': before['status'],
            'remotes': self.git(repo, 'remote', '-v'),
            'entries': before['staged'],
            'diff': self.git(repo, 'diff', '--binary', 'HEAD', '--'),
            'staged': self.git(repo, 'diff', '--cached', '--binary', '--'),
            'stashes': before['stashes'],
        }
        for view, output in expected.items():
            with self.subTest(view=view):
                self.assertEqual(self.inspect_checkout(repo, view), output)
                self.assertEqual(index.read_bytes(), index_before)
        self.assertEqual(self.state(repo), before)
        self.assertEqual(index.read_bytes(), index_before)

    def assert_old_refresh_detected(self, linked):
        repo, index = self.checkout(linked)
        before = self.state(repo)
        index_before = index.read_bytes()
        # Optional locks alone do not prevent diff from refreshing cached stat data.
        self.run_fixture_command(
            ['git', '-C', str(repo), 'diff', '--binary', 'HEAD', '--'],
            dict(self.env, GIT_OPTIONAL_LOCKS='0'),
        )
        self.assertNotEqual(index.read_bytes(), index_before,
                            'Control did not reproduce the old index refresh')
        self.assertEqual(self.state(repo), before,
                         'Control must change only cached index metadata')

    def test_only_named_views_on_supported_checkout_roots(self):
        repo, index = self.checkout(False)
        before = self.state(repo)
        self.inspect_checkout(repo, 'reset', status=2)
        self.inspect_checkout(repo, 'diff', '--output=patch', status=2)
        self.assertEqual(self.state(repo), before)
        subdirectory = repo / 'subdirectory'
        subdirectory.mkdir()
        self.assertIn(b'checkout root', self.inspect_checkout(subdirectory, 'status', status=1))
        self.git(repo, 'update-index', '--split-index')
        shared = list(index.parent.glob('sharedindex.*'))
        self.assertTrue(shared)
        for path in shared:
            os.utime(path, (946684800, 946684800))
        previous = [path.stat().st_mtime_ns for path in shared]
        self.assertIn(b'shared-index', self.inspect_checkout(repo, 'entries', status=1))
        self.assertEqual([path.stat().st_mtime_ns for path in shared], previous)

    def test_worktree_views_refuse_clean_filters_before_running_them(self):
        repo, _ = self.checkout(False)
        marker = self.root / 'filter-ran'
        self.git(repo, 'config', 'filter.fixture.clean', f'touch "{marker}"; cat')
        (repo / '.gitattributes').write_text('dirty.txt filter=fixture\n')
        for view in ('status', 'diff'):
            self.assertIn(b'filter', self.inspect_checkout(repo, view, status=1))
        self.assertTrue(self.inspect_checkout(repo, 'remotes'))
        self.assertFalse(marker.exists())

    def test_normal_checkout_preserved(self):
        self.assert_preserved(linked=False)

    def test_linked_worktree_preserved(self):
        self.assert_preserved(linked=True)

    def test_normal_checkout_detects_old_refresh(self):
        self.assert_old_refresh_detected(linked=False)

    def test_linked_worktree_detects_old_refresh(self):
        self.assert_old_refresh_detected(linked=True)


if __name__ == '__main__':
    unittest.main()

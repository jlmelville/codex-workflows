# codex-workflows: internal-skill-script: shared by the session selector and message search
from datetime import datetime, timezone
import shutil
import subprocess


class ReadError(Exception):
    def __init__(self, reason, line=None):
        super().__init__(reason)
        self.reason = reason
        self.line = line


def timestamp(value):
    if not isinstance(value, str):
        raise ValueError('timestamp must be a string')
    result = datetime.fromisoformat(value[:-1] + '+00:00' if value.endswith('Z') else value)
    if result.tzinfo is None or result.utcoffset() is None:
        raise ValueError('timestamp requires a timezone')
    return result.astimezone(timezone.utc)


def plain_sibling(path):
    """Only Codex rollout names identify two representations of one transcript."""
    return path.with_suffix('') if path.match('rollout-*.jsonl.zst') else None


def transcript_lines(path):
    """Stream UTF-8 lines. Callers use closing() so early exits also stop zstd."""
    if not path.name.endswith('.jsonl.zst'):
        with path.open(encoding='utf-8') as stream:
            yield from stream
        return

    executable = shutil.which('zstd')
    if executable is None:
        raise ReadError('zstd_unavailable')
    with subprocess.Popen([executable, '-d', '-c', '-q', '--', str(path)],
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                          text=True, encoding='utf-8') as process:
        try:
            yield from process.stdout
            if process.wait() != 0:
                raise ReadError('decompression_failed')
        finally:
            # A child session can be excluded while zstd still has a full pipe.
            if process.poll() is None:
                process.kill()

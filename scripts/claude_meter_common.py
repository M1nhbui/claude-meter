"""File helpers shared by the status line script and the hook script.

Must stay compatible with Python 3.9, the version macOS provides.
"""

import contextlib
import fcntl
import json
import os
import time
from pathlib import Path

DEFAULT_STATE_DIR = Path.home() / "Library" / "Application Support" / "ClaudeMeter"
LOCK_WAIT_SECONDS = 1.0
LOCK_RETRY_SECONDS = 0.01


def get_state_dir():
    """Return the state folder. Tests override it with an environment variable."""
    override = os.environ.get("CLAUDE_METER_STATE_DIR")
    return Path(override) if override else DEFAULT_STATE_DIR


def read_json_object(path):
    """Return the JSON object in a file, or {} if it is missing or damaged."""
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return value if isinstance(value, dict) else {}


def write_json_atomic(path, value):
    """Replace a file in one step, so readers never see half a file.

    Call this while holding the lock, because the temporary name is fixed.
    """
    temporary_path = path.with_name(path.name + ".tmp")
    temporary_path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")
    os.replace(temporary_path, path)


@contextlib.contextmanager
def file_lock(lock_path):
    """Hold an exclusive lock. Raise TimeoutError instead of waiting forever."""
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    deadline = time.monotonic() + LOCK_WAIT_SECONDS
    with open(lock_path, "a") as lock_file:
        while True:
            try:
                fcntl.flock(lock_file, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                if time.monotonic() >= deadline:
                    raise TimeoutError("lock is busy")
                time.sleep(LOCK_RETRY_SECONDS)
        # Closing the file releases the lock.
        yield

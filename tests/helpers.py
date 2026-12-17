"""Shared test setup. Everything runs in a temporary folder."""

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SCRIPTS = REPO / "scripts"
INSTALLER = REPO / "installer"
SAMPLES = REPO / "tests" / "samples"
# The same interpreter that the installed commands use.
PYTHON = "/usr/bin/python3"


class TemporaryStateTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="claude meter's test ")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.state_dir = self.root / "state folder"
        self.environment = {
            **os.environ,
            "HOME": str(self.root),
            "CLAUDE_METER_STATE_DIR": str(self.state_dir),
            "PYTHONDONTWRITEBYTECODE": "1",
        }

    def start_script(self, path, *arguments):
        return subprocess.Popen(
            [PYTHON, str(path), *map(str, arguments)],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=self.environment,
        )

    def run_script(self, path, data="", arguments=()):
        """Run a script and return (exit code, stdout, stderr)."""
        text = data if isinstance(data, str) else json.dumps(data)
        process = self.start_script(path, *arguments)
        stdout, stderr = process.communicate(text.encode())
        return process.returncode, stdout.decode(), stderr.decode()

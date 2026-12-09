"""Tests of the gitleaks version check in scripts/owner-setup.sh, run alone with stub tools."""

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent


def tools_check():
    """The GITLEAKS_VERSION line and the check_tools_cli function, cut from the wizard so that no stage runs."""
    text = (SCRIPTS / "owner-setup.sh").read_text()
    version = re.search(r"^GITLEAKS_VERSION=.*$", text, re.M).group(0)
    function = re.search(r"^check_tools_cli\(\) \{\n.*?^\}\n", text, re.M | re.S).group(0)
    return f"{version}\n{function}\ncheck_tools_cli || {{ echo \"$FAIL_MSG\"; exit 1; }}\n"


class GitleaksVersionTests(unittest.TestCase):
    def run_check(self, version):
        with tempfile.TemporaryDirectory() as folder:
            stubs = Path(folder)
            for name, body in (("gitleaks", f"echo v{version}"), ("gh", "exit 0")):
                (stubs / name).write_text(f"#!/bin/sh\n{body}\n")
                (stubs / name).chmod(0o755)
            env = {**os.environ, "PATH": f"{stubs}:{os.environ['PATH']}"}
            return subprocess.run(["bash", "-c", tools_check()], env=env, capture_output=True, text=True)

    def test_the_pinned_version_passes(self):
        result = self.run_check("8.30.1")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_a_newer_or_older_version_fails(self):
        for version in ("8.31.0", "8.30.0"):
            with self.subTest(version=version):
                result = self.run_check(version)
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.assertIn("Need exactly 8.30.1", result.stdout)


if __name__ == "__main__":
    unittest.main()

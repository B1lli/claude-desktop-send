"""Unit tests for claude-desktop-send CLI argument and fail-closed guards."""

import subprocess
import sys
import unittest
from pathlib import Path

CLI = Path(__file__).resolve().parent.parent / "bin" / "claude-desktop-send"


class TestClaudeDesktopSendCLI(unittest.TestCase):
    def run_cli(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(CLI), *args],
            capture_output=True,
            text=True,
        )

    def test_help_exits_zero(self) -> None:
        res = self.run_cli("--help")
        self.assertEqual(res.returncode, 0)
        self.assertIn("--session", res.stdout)
        self.assertIn("--list-sessions", res.stdout)
        self.assertIn("--dry-run", res.stdout)

    def test_missing_target_fails_closed(self) -> None:
        res = self.run_cli("hello without target")
        self.assertEqual(res.returncode, 2)
        self.assertIn("no target specified", res.stderr)

    def test_mutually_exclusive_targets_fail(self) -> None:
        res = self.run_cli("--session", "foo", "--new", "hello")
        self.assertEqual(res.returncode, 2)
        self.assertIn("mutually exclusive", res.stderr)

    def test_empty_message_fails(self) -> None:
        res = self.run_cli("--current", "   ")
        self.assertEqual(res.returncode, 1)
        self.assertIn("empty", res.stderr)


if __name__ == "__main__":
    unittest.main()

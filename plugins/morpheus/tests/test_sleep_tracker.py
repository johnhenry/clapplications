#!/usr/bin/env python3
"""Bad input to sleep_tracker.py is reported on stderr, not swallowed.

Uses a temporary state folder, never ~/.claude. Run: python3 test_sleep_tracker.py
"""

import json, os, subprocess, sys, tempfile, unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "scripts" / "sleep_tracker.py"


class StdinInput(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        self.file = self.dir / "sleep_state.json"
        self.file.write_text(json.dumps({
            "global": {"total_conversations": 0},
            "skills": {"/s": {"name": "s", "conversations_since_sleep": 0, "pressure": 0,
                              "tau": 20, "total_dreams": 1, "total_patches_proposed": 1}},
            "history": []}))

    def run_tracker(self, command, stdin):
        env = {**os.environ, "SLEEP_STATE_DIR": str(self.dir), "HOME": str(self.dir)}
        result = subprocess.run([sys.executable, str(SCRIPT), command],
                                input=stdin, capture_output=True, env=env)
        state = json.loads(self.file.read_text())
        return result, state["skills"]["/s"], state["global"]

    def test_record_reports_bad_input_and_still_counts(self):
        for bad in (b"{not json", b"\xff\xfe", b"[1]"):
            with self.subTest(bad):
                self.setUp()
                result, _, totals = self.run_tracker("record", bad)
                self.assertEqual(result.returncode, 0)
                self.assertIn(b"ignoring", result.stderr)
                self.assertEqual(totals["total_conversations"], 1)

    def test_record_is_quiet_without_input(self):
        result, _, totals = self.run_tracker("record", b"")
        self.assertEqual((result.returncode, result.stderr), (0, b""))
        self.assertEqual(totals["total_conversations"], 1)

    def test_record_uses_relevance(self):
        result, skill, _ = self.run_tracker("record", b'{"relevance": {"s": 0.5}}')
        self.assertEqual(result.stderr, b"")
        self.assertEqual(skill["conversations_since_sleep"], 0.5)

    def test_record_dream(self):
        result, skill, _ = self.run_tracker(
            "record-dream", b'{"skill_path": "/s", "dreams": 3, "patches_proposed": 1}')
        self.assertEqual(result.stderr, b"")
        self.assertEqual((skill["total_dreams"], skill["total_patches_proposed"]), (4, 2))
        self.assertEqual(skill["insight_rate"], 0.5)

    def test_record_dream_with_wrong_type_changes_nothing(self):
        result, skill, _ = self.run_tracker(
            "record-dream", b'{"skill_path": "/s", "dreams": 3, "patches_proposed": "two"}')
        self.assertEqual(result.returncode, 0)
        self.assertIn(b"dream not recorded", result.stderr)
        self.assertEqual((skill["total_dreams"], skill["total_patches_proposed"]), (1, 1))


if __name__ == "__main__":
    unittest.main()

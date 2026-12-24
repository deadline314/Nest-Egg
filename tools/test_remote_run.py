#!/usr/bin/env python3
"""tools/remote_run.py 與 remote-run.yml 的自檢（不連網路）：python tools/test_remote_run.py"""
import json
import re
import shlex
import tempfile
import unittest
from pathlib import Path

import remote_run

WORKFLOW = Path(__file__).resolve().parents[1] / ".github/workflows" / remote_run.WORKFLOW


class RemoteRunTest(unittest.TestCase):
    def test_arguments(self) -> None:
        self.assertEqual(remote_run.parse(["tests", "A,B"])["inputs"], {"suites": "A,B"})
        shot = remote_run.parse(["shot", "--scenario=place:x y", "--size=1920x1080", "--", "--scenario=hud", "--out=D:/x"])
        self.assertEqual(shot["out"], "D:/x")
        renders = json.loads(shot["inputs"]["renders"])
        self.assertEqual([entry["name"] for entry in renders], ["shot-1", "shot-2"])
        self.assertEqual([shlex.split(entry["args"]) for entry in renders], [["--scenario=place:x y", "--size=1920x1080"], ["--scenario=hud"]])
        movie = remote_run.parse(["movie", "--scenario=hud", "--seconds=8"])["inputs"]
        self.assertEqual(movie["seconds"], "8")
        self.assertEqual(json.loads(movie["renders"]), [{"name": "movie-1", "kind": "movie", "args": "--scenario=hud"}])
        for wrong in ([], ["push"], ["tests"], ["tests", "A;B"], ["shot"], ["movie", "--scenario=a", "--seconds=90"], ["shot", "--out", "x"]):
            with self.assertRaises(remote_run.RemoteRunError):
                remote_run.parse(wrong)

    def test_temporary_branch_stays_under_its_prefix(self) -> None:
        for name in ("main", "feature/remote-run", "HEAD", "中文", "../main"):
            self.assertRegex(remote_run.temp_branch(name, "ab12cd"), r"^remote/[A-Za-z0-9][A-Za-z0-9._-]*-ab12cd$")

    def test_new_failures_are_listed(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "tests" / "summary.log"
            log.parent.mkdir()
            log.write_text("  process 0: A\n[process 0] known failure: old\n[process 0] NEW FAILURE: broken\nchecks: 2, new failures: 1\n", encoding="utf-8")
            self.assertEqual(remote_run.summary_lines(Path(folder)), ["[process 0] NEW FAILURE: broken", "checks: 2, new failures: 1"])

    def test_workflow_keeps_inputs_out_of_the_shell(self) -> None:
        text = WORKFLOW.read_text(encoding="utf-8")
        for block in re.findall(r"^( *)run: \|\n((?:\1  .*\n|\n)+)", text, re.M):
            self.assertNotIn("${{", block[1])
        self.assertNotRegex(text, r"run: .*\$\{\{")
        self.assertIn("permissions:\n  contents: read\n", text)
        self.assertNotRegex(text, r"^  (push|pull_request|schedule):", "only manual runs")


if __name__ == "__main__":
    unittest.main()

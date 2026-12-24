#!/usr/bin/env python3
"""CI 分工、執行與彙整的自檢（不連網路、不用引擎）：python3 tools/ci/test_ci.py"""
import json
import re
import shlex
import sys
import tempfile
import unittest
from pathlib import Path

import plan as planning
import report
import run_job

ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github/workflows/tests.yml"


class PlanTest(unittest.TestCase):
    def test_every_command_points_at_a_real_script(self):
        for check in planning.load_checks()["checks"]:
            for command in check["commands"]:
                with self.subTest(command=command):
                    self.assertFalse(re.search(r"[|;&<>$`]", command), "commands run without a shell")
                    script = next((part for part in shlex.split(command) if part.endswith(".py") and "/" in part), None)
                    if script:
                        self.assertTrue((ROOT / script).is_file(), script)

    def test_outputs_do_not_collide_inside_a_job(self):
        outputs = [(check["job"], name) for check in planning.load_checks()["checks"] for command in check["commands"]
                   for name in re.findall(r"--output \{out\}/(\S+)", command)]
        self.assertEqual(len(outputs), len(set(outputs)))

    def test_mistakes_name_the_check(self):
        good = {"name": "A", "job": "one", "minutes": 1, "commands": ["true"]}
        for wrong in ({"job": "suites-1"}, {"minutes": 0}, {"commands": []}, {"name": ""}):
            with tempfile.TemporaryDirectory() as folder:
                path = Path(folder) / "checks.json"
                path.write_text(json.dumps({"suite_jobs": 1, "checks": [dict(good, **wrong)]}), encoding="utf-8")
                with self.assertRaisesRegex(planning.PlanError, "check 1"):
                    planning.load_checks(path)

    def test_never_more_than_eight_machines(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "checks.json"
            path.write_text(json.dumps({"suite_jobs": 8, "checks": [{"name": "A", "job": "one", "minutes": 1, "commands": ["true"]}]}), encoding="utf-8")
            with self.assertRaisesRegex(planning.PlanError, "at most 8"):
                planning.load_checks(path)

    def test_suites_are_split_once_each_and_evenly(self):
        groups = planning.split_evenly(["a", "b", "c", "d"], 2, {"a": 9, "b": 5, "c": 3, "d": 1}.__getitem__)
        self.assertEqual(groups, [["a"], ["b", "c", "d"]])

    def test_unlisted_suites_are_reported_but_other_jobs_stay(self):
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "list.log"
            log.write_text("SCRIPT ERROR: broken file\n", encoding="utf-8")
            suites, problems = planning.listed_suites(log)
        plan = planning.make_plan(planning.load_checks(), suites, {}, problems)
        self.assertIn("SCRIPT ERROR: broken file", plan["problems"])
        self.assertIn("chapter-1", plan["jobs"])
        self.assertFalse([job for job in plan["jobs"] if job.startswith("suites-")])


class RunTest(unittest.TestCase):
    def test_every_command_runs_and_every_reason_is_kept(self):
        with tempfile.TemporaryDirectory() as folder:
            out = Path(folder)
            (out / "commands").mkdir()
            raw = out / "probe.log"
            raw.write_text("fine\n  FAIL the door stays open\n", encoding="utf-8")
            say = shlex.quote(sys.executable) + " -c "
            check = {"name": "Three", "minutes": 1, "commands": [
                say + shlex.quote(f"print('raw diagnostics: {raw}'); raise SystemExit(1)"),
                say + shlex.quote("print('odd ending'); raise SystemExit(3)"),
                say + shlex.quote("print('ok')")]}
            stdout, sys.stdout = sys.stdout, (out / "printed.txt").open("w", encoding="utf-8")
            try:
                result = run_job.run_check(check, {}, out, None)
            finally:
                sys.stdout.close()
                sys.stdout = stdout
        self.assertFalse(result["passed"])
        self.assertEqual([command["exit"] for command in result["commands"]], [1, 3, 0])
        self.assertEqual([command["failures"] for command in result["commands"]], [["FAIL the door stays open"], ["odd ending"], []])

    def test_a_command_that_never_ends_is_stopped(self):
        with tempfile.TemporaryDirectory() as folder:
            result, _ = run_job.run_command("sleep 60", Path(folder) / "log", 1, None)
        self.assertEqual(result["exit"], 124)
        self.assertIn("stopped after", result["failures"][0])


class ReportTest(unittest.TestCase):
    data = {"checks": [{"name": "A", "job": "one"}, {"name": "B", "job": "two"}]}
    plan = {"jobs": {}, "suites": ["S"], "problems": [], "times": {}}

    @staticmethod
    def result(name, code=0, failures=(), suites=()):
        return {"job": "one", "seconds": 1.0, "suites": dict.fromkeys(suites, 1.0),
                "checks": [{"name": name, "passed": code == 0, "seconds": 1.0,
                            "commands": [{"command": "x", "exit": code, "seconds": 1.0, "failures": list(failures)}]}]}

    def test_all_green(self):
        results = [self.result("A"), self.result("B", suites=["S"])]
        self.assertEqual(report.collect_failures(self.data, self.plan, results, {"checks": {"result": "success"}}), [])

    def test_everything_wrong_is_listed_at_once(self):
        found = report.collect_failures(self.data, self.plan, [self.result("A", 1, ["first", "second"])], {"checks": {"result": "failure"}})
        self.assertEqual([name for name, _ in found], ["A", "A", "B", planning.SUITES_CHECK])

    def test_a_missing_plan_or_a_failed_job_is_never_green(self):
        results = [self.result("A"), self.result("B", suites=["S"])]
        self.assertTrue(report.collect_failures(self.data, None, results, {}))
        self.assertTrue(report.collect_failures(self.data, self.plan, results, {"prepare": {"result": "failure"}}))
        self.assertTrue(report.collect_failures(self.data, self.plan, results, {"checks": {"result": "cancelled"}}))


class WorkflowTest(unittest.TestCase):
    def test_machines_and_queue(self):
        text = WORKFLOW.read_text(encoding="utf-8")
        machines = len({check["job"] for check in planning.load_checks()["checks"]}) + planning.load_checks()["suite_jobs"]
        self.assertLessEqual(machines, planning.MAX_MACHINES)
        self.assertTrue("\nconcurrency:\n  group: tests\n  cancel-in-progress: false\n" in text, "one round at a time, whatever started it")


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""彙整所有機器的結果：一次列出全部失敗，並核對每一項檢查、每一個測試套件都真的跑過；少一項也算不通過。

用法：python3 tools/ci/report.py --results <放各台 result.json 的資料夾> [--plan <計畫 json>] [--needs <needs 的 json>] [--times-out <檔案>]
"""
import argparse
import json
import os
import sys
from pathlib import Path

import plan as planning

SLOWEST_SHOWN = 12


def load_results(folder):
    results, problems = [], []
    for path in sorted(Path(folder).rglob("result.json")):
        try:
            result = json.loads(path.read_text(encoding="utf-8"))
            result["job"], result["checks"], result["suites"]  # 缺欄位就當成壞掉的結果
            results.append(result)
        except (OSError, ValueError, KeyError, TypeError) as error:
            problems.append(("Result file", f"{path}: unreadable result: {error!r}"))
    return results, problems


def collect_failures(data, plan, results, needs):
    """回傳 [(檢查名稱, 原因)]；空的才算全部通過。"""
    failures = []
    for result in results:
        for check in result["checks"]:
            for command in check["commands"]:
                if command["exit"] != 0:
                    failures += [(check["name"], line) for line in command["failures"] or [f"exit {command['exit']}: {command['command']}"]]
            if not check["passed"] and not any(name == check["name"] for name, _ in failures):
                failures.append((check["name"], "marked as failed without a reason"))
    done = {check["name"] for result in results for check in result["checks"]}
    failures += [(check["name"], f"did not run or did not finish (job {check['job']})") for check in data["checks"] if check["name"] not in done]
    if plan is None:
        failures.append((planning.SUITES_CHECK, "no plan was made, so no test suite ran"))
    else:
        failures += [(planning.SUITES_CHECK, problem) for problem in plan["problems"]]
        ran = {name for result in results for name in result["suites"]}
        if not plan["suites"] and not plan["problems"]:
            failures.append((planning.SUITES_CHECK, "the plan holds no test suites"))
        failures += [(planning.SUITES_CHECK, f"suite did not finish: {name}") for name in plan["suites"] if name not in ran]
    failures += [(f"Job {name}", f"ended as {job['result']}") for name, job in sorted(needs.items()) if job["result"] not in ("success", "skipped")
                 and not (name in ("static", "checks") and failures)]
    return list(dict.fromkeys(failures))


def markdown(failures, results):
    lines = ["# Tests: " + (f"{len(failures)} failures" if failures else "all passed"), ""]
    if failures:
        lines += ["| Check | What went wrong |", "|---|---|"]
        lines += [f"| {name} | {reason.replace('|', '/')} |" for name, reason in failures] + [""]
    lines += ["| Machine | Seconds | Checks |", "|---|---:|---|"]
    lines += [f"| {result['job']} | {result['seconds']:.0f} | " + ", ".join(f"{check['name']} ({check['seconds']:.0f} s)" for check in result["checks"]) + " |"
              for result in results]
    slowest = sorted(((seconds, name) for result in results for name, seconds in result["suites"].items()), reverse=True)[:SLOWEST_SHOWN]
    lines += ["", "Slowest suites: " + ", ".join(f"{name} {seconds:.0f} s" for seconds, name in slowest)]
    return "\n".join(lines) + "\n"


def measured_times(plan, results):
    times = dict(plan["times"]) if plan else {}
    for result in results:
        times.update(result["suites"])
        times.update({check["name"]: check["seconds"] for check in result["checks"] if check["passed"] and check["name"] != planning.SUITES_CHECK})
    return times


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--results", type=Path, required=True)
    parser.add_argument("--plan", type=Path)
    parser.add_argument("--needs", default=os.environ.get("NEEDS", "{}"))
    parser.add_argument("--times-out", type=Path)
    args = parser.parse_args()
    data = planning.load_checks()
    try:
        plan = json.loads(args.plan.read_text(encoding="utf-8")) if args.plan else None
    except (OSError, ValueError):
        plan = None  # 準備階段沒做完；下面會列成失敗
    results, problems = load_results(args.results)
    failures = problems + collect_failures(data, plan, results, json.loads(args.needs))
    text = markdown(failures, results)
    print(text)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(text)
    if args.times_out:
        args.times_out.write_text(json.dumps(measured_times(plan, results), ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    for name in dict.fromkeys(name for name, _ in failures):  # 每項檢查一則標註，網頁和 API 都看得到
        reasons = [reason for other, reason in failures if other == name]
        print(f"::error title={name.replace(',', ' ').replace(':', ' ')}::" + "%0A".join(reason.replace("%", "%25") for reason in reasons[:20]))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""把完整測試分成幾台機器同時跑：檢查項目寫在 checks.json，測試套件依上次的耗時平均分組。

用法：python3 tools/ci/plan.py [--suites-log <列出套件的輸出>] [--times <耗時 json>] [--github-output <檔案>]
輸出一份 JSON 計畫：每台機器要做什麼、預估耗時，以及彙整時要核對的完整清單。
列不出套件時照樣排其他檢查，並把原因寫進 problems，由彙整（report.py）判定不通過。
"""
import argparse
import json
import os
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
CHECKS_FILE = HERE / "checks.json"
TIMES_FILE = HERE / "times.json"
STATIC_JOB = "static"  # 不用引擎，和「準備引擎」同時跑
SUITES_CHECK = "Game test suites"
DEFAULT_SUITE_SECONDS = 25.0
DEFAULT_CHECK_SECONDS = 60.0
MAX_MACHINES = 8  # GitHub 免費方案的機器大家共用，這個流程同時最多用這麼多台


class PlanError(Exception):
    """checks.json 寫錯；訊息要說得出是哪一項。"""


def load_checks(path=CHECKS_FILE):
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise PlanError(f"cannot read {path}: {error}") from error
    if type(data.get("suite_jobs")) is not int or data["suite_jobs"] < 1:
        raise PlanError(f"{path}: suite_jobs must be a whole number above 0")
    seen = set()
    for number, check in enumerate(data.get("checks", []), 1):
        where = f"{path}: check {number} ({check.get('name', 'no name')})"
        if not check.get("name") or check["name"] in seen or check["name"] == SUITES_CHECK:
            raise PlanError(f"{where}: needs a name of its own")
        seen.add(check["name"])
        if not re.fullmatch(r"[a-z0-9-]+", check.get("job", "")) or check["job"].startswith("suites-"):
            raise PlanError(f"{where}: job must be lower-case letters, digits and dashes, and not suites-*")
        if type(check.get("minutes")) not in (int, float) or check["minutes"] <= 0:
            raise PlanError(f"{where}: minutes must be above 0")
        commands = check.get("commands")
        if not isinstance(commands, list) or not commands or not all(isinstance(line, str) and line for line in commands):
            raise PlanError(f"{where}: commands must list at least one command")
    machines = len({check["job"] for check in data["checks"]} | {STATIC_JOB}) + data["suite_jobs"]
    if machines > MAX_MACHINES:
        raise PlanError(f"{path}: {machines} jobs, but at most {MAX_MACHINES} machines may run at the same time")
    return data


def load_times(*paths):
    """合併耗時紀錄，後面的蓋過前面的；讀不到就略過（只影響分組平不平均）。"""
    times = {}
    for path in paths:
        if path is None or not Path(path).is_file():
            continue
        try:
            found = json.loads(Path(path).read_text(encoding="utf-8"))
            times.update({name: float(seconds) for name, seconds in found.items()})
        except (OSError, ValueError, TypeError, AttributeError) as error:
            print(f"plan.py: ignoring {path}: {error}", file=sys.stderr)
    return times


def listed_suites(log):
    """從 smoke_test 的 --only=list 輸出讀出所有套件；回傳 (套件, 問題)。"""
    try:
        text = Path(log).read_text(encoding="utf-8", errors="replace")
    except OSError as error:
        return [], [f"Could not list the test suites: {error}"]
    match = re.search(r"^SUITES: (\S+)", text, re.M)
    if match is None:
        errors = [line.strip()[:300] for line in text.splitlines() if re.search(r"SCRIPT ERROR|Parse Error|^ERROR:", line)]
        return [], ["Could not list the test suites, none of them ran", *errors[:10]]
    return ["main", *match[1].split(",")], []


def split_evenly(names, groups, seconds_of):
    """耗時長的先放，每次放進目前最輕的一組。"""
    loads = [0.0] * groups
    split = [[] for _ in range(groups)]
    for name in sorted(names, key=lambda name: (-seconds_of(name), name)):
        lightest = loads.index(min(loads))
        loads[lightest] += seconds_of(name)
        split[lightest].append(name)
    return split


def make_plan(data, suites, times, problems=()):
    jobs = {}
    for check in data["checks"]:
        jobs.setdefault(check["job"], {"checks": [], "suites": []})["checks"].append(check["name"])
    groups = split_evenly(suites, min(data["suite_jobs"], len(suites)), lambda name: times.get(name, DEFAULT_SUITE_SECONDS)) if suites else []
    for number, group in enumerate(groups, 1):
        jobs[f"suites-{number}"] = {"checks": [], "suites": group}
    known = set(suites) | {check["name"] for check in data["checks"]}
    return {"jobs": jobs, "suites": sorted(suites), "problems": list(problems),
            "times": {name: seconds for name, seconds in times.items() if name in known}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--suites-log", type=Path)
    parser.add_argument("--times", type=Path)
    parser.add_argument("--github-output", type=Path, default=os.environ.get("GITHUB_OUTPUT"))
    args = parser.parse_args()
    try:
        data = load_checks()
    except PlanError as error:
        print(f"::error::{error}")
        return 1
    suites, problems = listed_suites(args.suites_log) if args.suites_log else ([], [])
    plan = make_plan(data, suites, load_times(TIMES_FILE, args.times), problems)
    text = json.dumps(plan, ensure_ascii=False)
    if args.github_output:
        with args.github_output.open("a", encoding="utf-8") as output:
            output.write(f"plan={text}\n")
            output.write("jobs=" + json.dumps([job for job in plan["jobs"] if job != STATIC_JOB]) + "\n")
    print(json.dumps(plan, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())

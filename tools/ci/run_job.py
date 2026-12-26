#!/usr/bin/env python3
"""跑完一台機器的全部檢查：同時跑幾項，每一項都會跑完，一項失敗不影響其他項；結果寫成 <out>/result.json 給 report.py 彙整。

用法：python3 tools/ci/run_job.py --job chapter-1 --godot <Godot> --out <新資料夾> [--plan <計畫 json>] [--parallel 3]
自己的電腦也能用；job 名稱在 checks.json，測試套件（suites-1、suites-2…）要給 --plan。
檢查設了 "alone": true 時（量真實時間的，例如音訊混音），等其他項目都跑完才單獨跑。
"""
import argparse
import json
import os
import re
import shlex
import signal
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import plan as planning

ROOT = Path(__file__).resolve().parents[2]
SUITE_MINUTES = 40
SUITE_COMMANDS = ["bash tools/run_tests_parallel.sh --only={suites} {cores}", "python3 tools/check_dummy_texture_exit.py {out}/test-logs"]
FAILURE_LINE = re.compile(r"NEW FAILURE: |\bFAIL(?:ED)?\b|^BOUNDED_RUN: |^SUITE_STUCK: |did not finish|was stopped: |^  script error: |^\w*(?:Error|Exception)\b|^SystemExit|probe failed|執行失敗|和目前的資料不同")
RAW_LOG = re.compile(r"^raw diagnostics: (.+)$")
LINES_SHOWN = 300
FAILURES_KEPT = 60
_print_lock = threading.Lock()


def read_lines(path):
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return []


def failure_lines(output):
    """從輸出挑出看得懂的失敗原因；探針只印哪一段失敗時，再讀它指的紀錄檔。"""
    found = []
    for line in output:
        raw = RAW_LOG.match(line.strip())
        if raw:
            found += [text for text in read_lines(raw[1]) if re.match(r"\s*(?:FAIL\b|SCRIPT ERROR|ERROR:)", text)]
        elif FAILURE_LINE.search(line):
            found.append(line)
    if not found:  # 沒有認得的格式：給最後幾行，不能只說「失敗」
        found = [line for line in output if line.strip()][-8:]
    return list(dict.fromkeys(line.strip()[:400] for line in found))[:FAILURES_KEPT]


def stop_group(process):
    for sign in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(process.pid, sign)
            process.wait(timeout=10)
        except (ProcessLookupError, subprocess.TimeoutExpired):
            continue


def run_command(command, log, seconds, environment):
    started = time.monotonic()
    problem = ""
    with log.open("wb") as stream:
        try:
            process = subprocess.Popen(shlex.split(command), cwd=ROOT, env=environment, stdin=subprocess.DEVNULL,
                                       stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
        except OSError as error:
            code, problem = 127, f"could not start: {error}"
        else:
            try:
                code = process.wait(timeout=max(1.0, seconds))
            except subprocess.TimeoutExpired:
                stop_group(process)
                code, problem = 124, f"stopped after {seconds / 60:.0f} minutes"
    output = read_lines(log)
    failures = [] if code == 0 else ([problem] if problem else []) + failure_lines(output)
    return {"command": command, "exit": code, "seconds": round(time.monotonic() - started, 1), "failures": failures}, output


def run_check(check, values, out, environment):
    """一項檢查的每一條命令都跑，前一條失敗也繼續。"""
    deadline = time.monotonic() + check["minutes"] * 60
    slug = re.sub(r"[^a-z0-9]+", "-", check["name"].lower()).strip("-")
    commands, shown = [], []
    for number, template in enumerate(check["commands"], 1):
        command = template
        for name, value in values.items():
            command = command.replace("{" + name + "}", value)
        result, output = run_command(command, out / "commands" / f"{slug}-{number}.log", deadline - time.monotonic(), environment)
        commands.append(result)
        shown += [f"$ {command}", *output[-LINES_SHOWN:], f"exit {result['exit']} after {result['seconds']:.0f} s"]
    passed = all(command["exit"] == 0 for command in commands)
    with _print_lock:
        print(f"::group::{'PASS' if passed else 'FAIL'} {check['name']} ({sum(c['seconds'] for c in commands):.0f} s)")
        print("\n".join(line.replace("::", ": :") for line in shown))
        print("::endgroup::", flush=True)
    return {"name": check["name"], "passed": passed, "seconds": round(sum(c["seconds"] for c in commands), 1), "commands": commands}


def suite_times(log_dir):
    found = {}
    for log in sorted(Path(log_dir).glob("shard_*.log")):
        for line in read_lines(log):
            match = re.match(r"^SUITE_TIME (\S+) ([\d.]+)$", line)
            if match:
                found[match[1]] = float(match[2])
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--job", required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--godot", default=os.environ.get("GODOT", ""))
    parser.add_argument("--plan", type=Path)
    parser.add_argument("--parallel", type=int, default=3)
    args = parser.parse_args()
    try:
        data = planning.load_checks()
        plan = json.loads(args.plan.read_text(encoding="utf-8")) if args.plan else planning.make_plan(data, [], planning.load_times(planning.TIMES_FILE))
    except (planning.PlanError, OSError, ValueError) as error:
        print(f"::error::{error}")
        return 1
    if args.job not in plan["jobs"]:
        parser.error(f"unknown job {args.job}; choose from {', '.join(plan['jobs'])}")
    out = args.out.resolve()
    (out / "commands").mkdir(parents=True)
    job, times, cores = plan["jobs"][args.job], plan["times"], os.cpu_count() or 4
    checks = [check for check in data["checks"] if check["name"] in job["checks"]]
    environment = dict(os.environ, GODOT=args.godot, LOG_DIR=str(out / "test-logs"), PYTHONUNBUFFERED="1")
    if job["suites"]:
        checks.append({"name": planning.SUITES_CHECK, "minutes": SUITE_MINUTES, "commands": SUITE_COMMANDS})
        (out / "test-logs").mkdir()
        # run_tests_parallel.sh 依這份紀錄把套件分給各個程序。
        (ROOT / ".godot/suite_times.txt").write_text("".join(f"{name} {times[name]:.1f}\n" for name in job["suites"] if name in times))
    if args.job != planning.STATIC_JOB and not Path(args.godot).is_file():
        parser.error("provide an existing engine with --godot or GODOT")
    # 套件的程序數等於核心數：多開只會互相搶，最長的那個套件反而更慢。
    values = {"godot": args.godot, "out": out.as_posix(), "icon_python": os.environ.get("ICON_PYTHON", sys.executable),
              "suites": ",".join(job["suites"]), "cores": str(cores)}
    checks.sort(key=lambda check: -times.get(check["name"], planning.DEFAULT_CHECK_SECONDS))
    started = time.monotonic()
    with ThreadPoolExecutor(max(1, args.parallel)) as pool:
        results = list(pool.map(lambda check: run_check(check, values, out, environment), [c for c in checks if not c.get("alone")]))
    results += [run_check(check, values, out, environment) for check in checks if check.get("alone")]
    result = {"job": args.job, "seconds": round(time.monotonic() - started, 1), "checks": results, "suites": suite_times(out / "test-logs")}
    (out / "result.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    failed = [check["name"] for check in results if not check["passed"]]
    print(f"{args.job}: {len(results) - len(failed)} of {len(results)} checks passed in {result['seconds']:.0f} s" + (f"; failed: {'; '.join(failed)}" if failed else ""))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

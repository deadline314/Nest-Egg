#!/usr/bin/env python3
"""把測試、截圖、錄影丟到 GitHub 的機器跑，等完成後把結果下載回來。不佔用這台電腦，也不用排隊。

用法（在自己的 worktree 裡，先提交改動）：
  python tools/remote_run.py tests MeleeSuite,NpcSuite
  python tools/remote_run.py shot --scenario=spots:ch1_rooftop
  python tools/remote_run.py shot --scenario=hud -- --scenario=pawn       # 用 -- 隔開多組，各用一台機器同時拍
  python tools/remote_run.py movie --scenario=combat_reel --only=1 --seconds=5
選項：--out=<資料夾>（預設 D:/NestEggScratch/remote/<run id>/）、--seconds=<每段錄影秒數 1～60，從遊戲開啟算起，含進場>；其他參數原樣交給 tools/screenshot.tscn。

一件大約 2～4 分鐘，但同一個 GitHub 帳號的所有專案合計最多同時 20 台機器，滿的時候要排隊。

流程：把目前的 HEAD 推到暫時分支 remote/<分支名>-<隨機碼> → 觸發 main 上的 remote-run.yml → 等完成 → 下載 → 刪掉自己推的暫時分支。
結束代碼：0 全部成功；1 測試或出圖失敗；2 沒有跑成（參數錯、有沒提交的改動、推送或觸發失敗、等太久）。
"""
import json
import re
import secrets
import shlex
import subprocess
import sys
import time
from pathlib import Path

WORKFLOW = "remote-run.yml"
DEFAULT_OUT = Path("D:/NestEggScratch/remote")
TEMP_PREFIX = "remote/"
POLL_SECONDS = 15
START_SECONDS = 120
MAX_WAIT_SECONDS = 3 * 3600
MAX_QUERY_FAILURES = 20
USAGE = __doc__.split("\n\n")[1]
# 引擎匯入時自己產生的檔案，沒提交也不影響結果。
GENERATED = (".uid", ".import")


class RemoteRunError(Exception):
    """沒辦法開始或等到結果的問題。"""


def run(*command: str) -> str:
    result = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if result.returncode != 0:
        raise RemoteRunError(f"{' '.join(command[:3])} 失敗：{(result.stderr or result.stdout).strip()}")
    return result.stdout


def parse(arguments: list[str]) -> dict:
    if not arguments or arguments[0] not in ("tests", "shot", "movie"):
        raise RemoteRunError(USAGE)
    kind, rest = arguments[0], arguments[1:]
    options = {"out": "", "seconds": "5"}
    groups: list[list[str]] = [[]]
    for argument in rest:
        name, _, value = argument.partition("=")
        if argument == "--":
            groups.append([])
        elif name in ("--out", "--seconds"):
            if not value:
                raise RemoteRunError(f"{name} 要寫成 {name}=<值>")
            options[name[2:]] = value
        else:
            groups[-1].append(argument)
    if not re.fullmatch(r"[1-9]|[1-5][0-9]|60", options["seconds"]):
        raise RemoteRunError("--seconds 要是 1～60 的整數")
    if kind == "tests":
        suites = ",".join(name for group in groups for name in group)
        if not re.fullmatch(r"\w+(,\w+)*", suites, re.ASCII):
            raise RemoteRunError("tests 後面要接套件名稱，用逗號分隔，例如 tests MeleeSuite,NpcSuite")
        inputs = {"suites": suites}
    else:
        renders = [{"name": f"{kind}-{number}", "kind": kind, "args": shlex.join(group)}
                   for number, group in enumerate(filter(None, groups), 1)]
        if not renders:
            raise RemoteRunError(f"{kind} 後面要接截圖工具的參數，例如 {kind} --scenario=hud")
        inputs = {"renders": json.dumps(renders), "seconds": options["seconds"]}
    return {"inputs": inputs, "out": options["out"]}


def temp_branch(branch: str, token: str) -> str:
    """暫時分支名。加隨機碼：同一條分支可以同時跑好幾件，先跑完的不會刪到別人還在用的。"""
    name = re.sub(r"[^A-Za-z0-9._-]+", "-", branch).strip("-.") or "head"
    return f"{TEMP_PREFIX}{name}-{token}"


def check_clean() -> None:
    entries = [entry for entry in run("git", "status", "--porcelain", "-z").split("\0") if entry]
    changed = [entry for entry in entries if not entry.startswith("??")]
    untracked = [entry[3:] for entry in entries if entry.startswith("??") and not entry.endswith(GENERATED)]
    if changed:
        raise RemoteRunError("有沒提交的改動，遠端看不到，先提交再跑：\n  " + "\n  ".join(changed[:20]))
    if untracked:
        print("提醒：這些新檔案沒有加進 git，遠端不會有：\n  " + "\n  ".join(untracked[:20]), flush=True)


def find_run(branch: str) -> str:
    deadline = time.monotonic() + START_SECONDS
    while time.monotonic() < deadline:
        runs = json.loads(run("gh", "run", "list", "--workflow", WORKFLOW, "--limit", "50", "--json", "databaseId,displayTitle"))
        for entry in runs:
            if entry["displayTitle"].endswith(" " + branch):
                return str(entry["databaseId"])
        time.sleep(3)
    raise RemoteRunError(f"觸發後 {START_SECONDS} 秒內找不到這次執行（{branch}），到 GitHub 的 Actions 頁看看")


def wait_for(run_id: str) -> dict:
    deadline = time.monotonic() + MAX_WAIT_SECONDS
    seen: dict[str, str] = {}
    failures = 0
    while True:
        try:
            state = json.loads(run("gh", "run", "view", run_id, "--json", "status,conclusion,jobs"))
            failures = 0
        except RemoteRunError as error:
            failures += 1  # 網路偶爾會斷，斷太久才放棄
            if failures >= MAX_QUERY_FAILURES:
                raise error
            time.sleep(POLL_SECONDS)
            continue
        for job in state["jobs"]:
            now = job["conclusion"] or job["status"]
            if now != "skipped" and seen.get(job["name"]) != now:
                seen[job["name"]] = now
                print(f"  {job['name']}: {now}{duration(job)}", flush=True)
        if state["status"] == "completed":
            return state
        if time.monotonic() > deadline:
            raise RemoteRunError(f"等了 {MAX_WAIT_SECONDS // 3600} 小時還沒完成：gh run view {run_id}")
        time.sleep(POLL_SECONDS)


def duration(job: dict) -> str:
    try:
        begin, end = (time.mktime(time.strptime(job[key], "%Y-%m-%dT%H:%M:%SZ")) for key in ("startedAt", "completedAt"))
    except (KeyError, TypeError, ValueError, OverflowError):
        return ""
    return f"（{(end - begin) / 60:.1f} 分鐘）" if job.get("conclusion") and end >= begin else ""


def summary_lines(folder: Path) -> list[str]:
    """紀錄裡要給人看的行：測試的新失敗、停掉或沒跑完的程序、總數；出圖時的腳本錯誤。"""
    wanted = re.compile(r"NEW FAILURE|^checks: |did not finish|was stopped|Detected script errors|SCRIPT ERROR|Parse Error")
    logs = [folder / "tests" / "summary.log", *sorted(folder.glob("*/godot.log"))]
    return [line for log in logs if log.is_file()
            for line in log.read_text(encoding="utf-8", errors="replace").splitlines() if wanted.search(line)]


def report(run_id: str, state: dict, folder: Path) -> int:
    try:
        folder.mkdir(parents=True, exist_ok=True)
        run("gh", "run", "download", run_id, "--dir", str(folder))
    except (RemoteRunError, OSError) as error:
        print(f"下載結果失敗：{error}", file=sys.stderr)
        return 1
    for line in summary_lines(folder):
        print(line)
    for path in sorted(folder.rglob("*")):
        if path.is_file():
            print(path.as_posix())
    passed = state["conclusion"] == "success"
    print("結果：" + ("成功" if passed else f"失敗（{state['conclusion']}），細節：gh run view {run_id} --log-failed"))
    return 0 if passed else 1


def main(arguments: list[str]) -> int:
    request = parse(arguments)
    check_clean()
    current = run("git", "rev-parse", "--abbrev-ref", "HEAD").strip()
    branch = temp_branch(current, secrets.token_hex(3))
    run("git", "push", "--quiet", "origin", f"HEAD:refs/heads/{branch}")
    print(f"已推到暫時分支 {branch}", flush=True)
    run_id = ""
    finished = False
    try:
        fields = [part for name, value in {"ref": branch, **request["inputs"]}.items() for part in ("-f", f"{name}={value}")]
        run("gh", "workflow", "run", WORKFLOW, "--ref", "main", *fields)
        run_id = find_run(branch)
        print(f"執行 {run_id}：等待完成", flush=True)
        state = wait_for(run_id)
        finished = True
        return report(run_id, state, Path(request["out"]) if request["out"] else DEFAULT_OUT / run_id)
    finally:
        if run_id and not finished:
            subprocess.run(["gh", "run", "cancel", run_id], capture_output=True)  # 中途放棄就別再佔著機器
        try:
            run("git", "push", "--quiet", "origin", "--delete", f"refs/heads/{branch}")
        except RemoteRunError as error:
            print(f"暫時分支 {branch} 沒有刪掉，不重試：{error}", file=sys.stderr)


if __name__ == "__main__":
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8", errors="replace")
    try:
        sys.exit(main(sys.argv[1:]))
    except RemoteRunError as problem:
        print(problem, file=sys.stderr)
        sys.exit(2)
    except KeyboardInterrupt:
        sys.exit(130)

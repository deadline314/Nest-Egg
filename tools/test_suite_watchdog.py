#!/usr/bin/env python3
"""單一測試套件卡住時（無窮迴圈、等不到訊號），平行測試會自己停下來、印出套件名稱，並以失敗結束。
用法：python tools/test_suite_watchdog.py --godot <Godot>
"""
import argparse
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASH = shutil.which("bash") or "bash"
LIMIT = 3


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT"), required="GODOT" not in os.environ)
    args = parser.parse_args()
    failed = False
    for suite in ("stuck_loop", "stuck_wait"):
        with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as logs:
            env = dict(os.environ, GODOT=args.godot, SUITE_SECONDS=str(LIMIT), BOUNDED_SECONDS="90",
                       LOG_DIR=Path(logs).as_posix(), TEST_RUN_LOCK="0")
            started = time.monotonic()
            run = subprocess.run([BASH, "tools/run_tests_parallel.sh", "--only=" + suite, "1"], cwd=ROOT, env=env,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=150)
            took = time.monotonic() - started
        output = run.stdout.decode("utf-8", "replace")
        passed = run.returncode != 0 and "SUITE_STUCK: " + suite in output and "BOUNDED_RUN" not in output
        print(f"{suite}: {'PASS' if passed else 'FAIL'} exit={run.returncode} seconds={took:.0f}")
        if not passed:
            print(output)
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

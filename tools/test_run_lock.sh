# 同一台電腦一次只跑一批測試：多個 worktree 同時跑會吃光記憶體與 CPU，所有人都變慢。
# 用 source 載入後呼叫 acquire_test_run_lock；鎖放在所有 worktree 共用的 git 目錄，程序結束時自動釋放。
# 不要排隊時設 TEST_RUN_LOCK=0。自我檢查：bash tools/test_run_lock.sh --self-test

acquire_test_run_lock() {
	[ "${TEST_RUN_LOCK:-1}" = "0" ] && return 0
	local root owner announced=0
	root="${TEST_RUN_LOCK_ROOT:-$(git rev-parse --git-common-dir 2>/dev/null)}"
	[ -d "$root" ] || return 0
	TEST_RUN_LOCK_DIR="$root/test-run.lock"
	while ! mkdir "$TEST_RUN_LOCK_DIR" 2>/dev/null; do
		if [ ! -w "$root" ]; then
			TEST_RUN_LOCK_DIR=""
			return 0
		fi
		owner="$(cat "$TEST_RUN_LOCK_DIR/pid" 2>/dev/null)"
		# ponytail: 用 PID 判斷持有者還在不在；PID 被別的程序重用時靠 40 分鐘上限解開。
		if { [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; } || [ -n "$(find "$TEST_RUN_LOCK_DIR" -maxdepth 0 -mmin +40 2>/dev/null)" ]; then
			rm -rf "$TEST_RUN_LOCK_DIR"
			continue
		fi
		if [ "$announced" -eq 0 ]; then
			echo "Another test run is in progress ($(cat "$TEST_RUN_LOCK_DIR/where" 2>/dev/null)); waiting for it to finish..."
			announced=1
		fi
		sleep "${TEST_RUN_LOCK_POLL:-5}"
	done
	echo "$$" > "$TEST_RUN_LOCK_DIR/pid"
	pwd > "$TEST_RUN_LOCK_DIR/where"
	trap release_test_run_lock EXIT
}

release_test_run_lock() {
	[ -n "${TEST_RUN_LOCK_DIR:-}" ] && [ "$(cat "$TEST_RUN_LOCK_DIR/pid" 2>/dev/null)" = "$$" ] && rm -rf "$TEST_RUN_LOCK_DIR"
	return 0
}

if [ "${BASH_SOURCE[0]}" = "$0" ] && [ "${1:-}" = "--self-test" ]; then
	export TEST_RUN_LOCK_ROOT="$(mktemp -d)" TEST_RUN_LOCK_POLL=0.2
	self="$0"
	hold() { bash -c 'source "$1"; acquire_test_run_lock >/dev/null; echo "start $2"; sleep 1; echo "end $2"' _ "$self" "$1"; }
	order="$({ hold a & hold b & wait; } | cut -d' ' -f1 | tr '\n' ' ')"
	left="$(ls "$TEST_RUN_LOCK_ROOT")"
	mkdir "$TEST_RUN_LOCK_ROOT/test-run.lock"
	bash -c 'echo $$' > "$TEST_RUN_LOCK_ROOT/test-run.lock/pid"
	stale="$(hold c | wc -l | tr -d ' ')"
	rm -rf "$TEST_RUN_LOCK_ROOT"
	if [ "$order" = "start end start end " ] && [ -z "$left" ] && [ "$stale" = "2" ]; then
		echo "test_run_lock: ok"
	else
		echo "test_run_lock: FAILED order=[$order] left=[$left] stale=[$stale]" >&2
		exit 1
	fi
fi

class_name SuiteWatchdog
extends RefCounted
## 單一套件跑太久就印出它的名稱並結束程序，不讓整輪測試等到外面的時間上限。
## 在另一條執行緒計時：主執行緒卡在無窮迴圈裡、或永遠等不到訊號，都數得到。

## 最慢的套件在 CI 約 7 分鐘。環境變數 SUITE_SECONDS 可以改。
const LIMIT_SECONDS := 900.0
const TICK_MSEC := 250
## 自我檢查用的假套件（tools/test_suite_watchdog.py）：stuck_loop 卡在迴圈裡，stuck_wait 等不到訊號。
const STUCK_LOOP := "stuck_loop"
const STUCK_WAIT := "stuck_wait"

signal _never

var _thread := Thread.new()
var _lock := Mutex.new()
var _suite := ""
var _spent := 0.0
var _done := false
var _limit := LIMIT_SECONDS


func begin(suite: String) -> void:
	_lock.lock()
	_suite = suite
	_spent = 0.0
	_lock.unlock()
	if not _thread.is_started():
		var wanted := OS.get_environment("SUITE_SECONDS").to_float()
		_limit = wanted if wanted > 0.0 else LIMIT_SECONDS
		_thread.start(_watch)


## 全部套件跑完：結束計時的執行緒。
func stop() -> void:
	if not _thread.is_started():
		return
	_lock.lock()
	_done = true
	_lock.unlock()
	_thread.wait_to_finish()


func get_stuck(kind: String) -> void:
	begin(kind)
	while kind == STUCK_LOOP:
		pass
	await _never


func _watch() -> void:
	while true:
		OS.delay_msec(TICK_MSEC)
		_lock.lock()
		_spent += TICK_MSEC / 1000.0  # 自己累加，電腦睡著的時間不算
		var suite := _suite
		var over := _spent >= _limit
		var done := _done
		_lock.unlock()
		if done:
			return
		if over:
			printerr("SUITE_STUCK: %s 跑了超過 %d 秒還沒結束，停止這個程序。" % [suite, roundi(_limit)])
			OS.kill(OS.get_process_id())
			return

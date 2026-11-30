class_name VoiceBank
extends RefCounted
## 說話聲音節的快取：每個講者第一次要用時在背景執行緒算好（VoiceSynth），之後只讀。
## 還沒算好時 get_bank 回傳空陣列（那幾個字不響，不卡畫面）。
## 背景工作一定要收回（wait_for_task_completion）：做完的在下一次查詢時收；說話的節點離開場景樹時（含關遊戲）
## 用 reap(true) 等全部做完，否則關遊戲時還掛著的工作會讓引擎在結束時當掉。

static var _banks: Dictionary[String, Array] = {}
static var _pending: Dictionary[String, int] = {}
## 背景工作的 id（鍵同上），收回後刪掉。
static var _tasks: Dictionary[String, int] = {}
static var _mutex := Mutex.new()
## 測試與工具用：同步算（不開執行緒）。
static var synchronous := false


static func key_of(profile: VoiceProfile, whisper: bool) -> String:
	return profile.synth_key() + ("|w" if whisper else "")


## 這個講者的音節；還沒算好時開始在背景算並回傳空陣列。
static func get_bank(profile: VoiceProfile, whisper := false) -> Array:
	reap()
	var key := key_of(profile, whisper)
	_mutex.lock()
	var bank: Variant = _banks.get(key)
	_mutex.unlock()
	if bank != null:
		return bank
	warm(profile, whisper)
	_mutex.lock()
	bank = _banks.get(key, [])
	_mutex.unlock()
	return bank


static func is_ready(profile: VoiceProfile, whisper := false) -> bool:
	_mutex.lock()
	var ready := _banks.has(key_of(profile, whisper))
	_mutex.unlock()
	return ready


## 先算好（講者開口前呼叫，例如場景開始時）。
static func warm(profile: VoiceProfile, whisper := false) -> void:
	if profile == null:
		return
	var key := key_of(profile, whisper)
	_mutex.lock()
	var busy := _banks.has(key) or _pending.has(key)
	if not busy:
		_pending[key] = 1
	_mutex.unlock()
	if busy:
		return
	if synchronous:
		_render(profile, whisper, key)
		return
	var task := WorkerThreadPool.add_task(_render.bind(profile, whisper, key), false, "voice bank")
	_mutex.lock()
	_tasks[key] = task
	_mutex.unlock()


## 收回做完的背景工作；block：等全部做完（關閉、離開場景樹時）。只在主執行緒呼叫。
static func reap(block := false) -> void:
	if _tasks.is_empty():
		return
	_mutex.lock()
	var ids := _tasks.duplicate()
	_mutex.unlock()
	for key: String in ids:
		var task: int = ids[key]
		if block or WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			_mutex.lock()
			_tasks.erase(key)
			_mutex.unlock()


static func _render(profile: VoiceProfile, whisper: bool, key: String) -> void:
	var bank := VoiceSynth.render_bank(profile, whisper)
	_mutex.lock()
	_banks[key] = bank
	_pending.erase(key)
	_mutex.unlock()


## 等背景的工作做完（測試與工具用）。
static func wait_idle(timeout_msec := 5000) -> bool:
	reap(true)
	var until := Time.get_ticks_msec() + timeout_msec
	while Time.get_ticks_msec() < until:
		_mutex.lock()
		var idle := _pending.is_empty()
		_mutex.unlock()
		if idle:
			return true
		OS.delay_msec(5)
	return false


static func clear() -> void:
	_mutex.lock()
	_banks.clear()
	_mutex.unlock()

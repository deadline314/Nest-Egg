class_name NoticeQueue
extends RefCounted
## 還不能出的橫幅文字（NE-591）：公告等頭目戰的關鍵操作結束，區域挑戰等畫面靜下來。先後規則見 TextTraffic，秒數在 data/ui/hud_rules.json。

## 每則：{text, voice, waited}
var _waiting: Array[Dictionary] = []
var _quiet := 0.0


func add(text: String, voice: int) -> void:
	if not _waiting.any(func(entry: Dictionary) -> bool: return entry["text"] == text):
		_waiting.append({"text": text, "voice": voice, "waited": 0.0})


func remove(text: String) -> void:
	_waiting = _waiting.filter(func(entry: Dictionary) -> bool: return entry["text"] != text)
	if _waiting.is_empty():
		TextTraffic.release(self)


func clear() -> void:
	_waiting.clear()
	TextTraffic.release(self)


func is_empty() -> bool:
	return _waiting.is_empty()


## 這一格輪到誰：回傳那一則並移出；還沒輪到就回傳空字典。公告講的是當下的事，等太久就不出了。
func next(delta: float) -> Dictionary:
	for entry in _waiting:
		entry["waited"] += delta
	var limit := HudRules.text_timing("notice_wait_seconds")
	_waiting = _waiting.filter(func(entry: Dictionary) -> bool: return entry["voice"] != TextTraffic.Voice.ANNOUNCE or entry["waited"] <= limit)
	if _waiting.is_empty():
		TextTraffic.release(self)
		return {}
	var notices := _waiting.filter(func(entry: Dictionary) -> bool: return entry["voice"] == TextTraffic.Voice.ANNOUNCE)
	var entry: Dictionary = notices[0] if not notices.is_empty() else _waiting[0]
	if not TextTraffic.claim(self, entry["voice"]):
		_quiet = 0.0
		return {}
	_quiet += delta
	if entry["voice"] == TextTraffic.Voice.CHALLENGE and _quiet < HudRules.text_timing("challenge_settle_seconds"):
		return {}
	_quiet = 0.0
	_waiting.erase(entry)
	TextTraffic.release(self)
	return entry

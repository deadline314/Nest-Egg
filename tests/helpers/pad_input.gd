class_name PadInput
extends RefCounted
## 測試按動作的入口。平常等於 Input.action_press；加上 -- --pad 時改送「真的手把會送的事件」（按鈕與搖桿），
## 同一批測試就等於只用手把再玩一遍：哪個動作在手把上沒有鍵、哪裡只收鍵盤或滑鼠，當場就會失敗。
## 合成事件不代替實體手把。

const DEVICE := 999

static var enabled := false
## 沒有手把鍵可按的動作（有值就是漏綁）。
static var missing: Dictionary[StringName, bool] = {}
static var _held: Dictionary[StringName, float] = {}


static func press(action: StringName, strength := 1.0) -> void:
	if not enabled:
		Input.action_press(action, strength)
		return
	# 搖桿同一時間只在一個位置：推向另一邊，原來那一邊就算放開了。
	var pushed := event_for(action) as InputEventJoypadMotion
	for other: StringName in _held.keys():
		var source := event_for(other) as InputEventJoypadMotion
		if pushed != null and source != null and source.axis == pushed.axis and signf(source.axis_value) != signf(pushed.axis_value):
			_held.erase(other)
	_held[action] = strength
	_send(action, true)


static func release(action: StringName) -> void:
	if not enabled:
		Input.action_release(action)
		return
	if not _held.erase(action) and event_for(action) is InputEventJoypadMotion:
		return  # 搖桿已經推到別的方向，放開舊的那一邊不該讓它回中
	_send(action, false)


static func _send(action: StringName, pressed: bool) -> void:
	var source := event_for(action)
	if source == null:
		missing[action] = true
		push_error("[PadInput] %s 沒有手把按鍵" % action)
		return
	var event := source.duplicate() as InputEvent
	event.device = DEVICE
	if event is InputEventJoypadButton:
		event.pressed = pressed
		event.pressure = 1.0 if pressed else 0.0
	else:
		event.axis_value = signf(event.axis_value) * _held.get(action, 0.0)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## 動作在手把上的那個輸入：有搖桿或扳機就用它（玩家也是推搖桿走路），沒有才用按鈕。
static func event_for(action: StringName) -> InputEvent:
	var button: InputEvent = null
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadMotion:
			return event
		if event is InputEventJoypadButton and button == null:
			button = event
	return button

extends Control
## Persistent recovery affordance; pause ownership remains with the Main coordinator.
signal retry_requested
signal cancel_requested
var presentation := "radio"
var allow_cancel := true
var retry_button: Button
var cancel_button: Button
var _message: Label


func _ready() -> void:
	# 蓋住遊戲的畫面：疊在遊戲上的演出（地點標示）看到它就藏起來（UiLayers.gameplay_covered）。
	add_to_group(UiLayers.COVER_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(FocusHintBar.OWN_HINTS_GROUP)
	UiKit.fit_to_viewport(self)
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	# An automatic stage may finish before the underlying world has rendered.
	# Its recovery stays visually stable instead of exposing that stale frame.
	shade.color = Color(UiStyle.color(&"panel"), 1.0 if presentation in ["event", "pickup"] else 0.88)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	UiFx.dress(self, shade, true)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UiPanel.new(copy("存檔", "進行状況の保存", "Saving progress"))
	panel.custom_minimum_size.x = 420
	center.add_child(panel)
	_message = UiKit.label("", UiKit.FS_BODY)
	_message.custom_minimum_size.x = 390
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.body.add_child(_message)
	panel.body.add_child(UiDivider.new())
	retry_button = UiKit.button(copy("再存一次", "保存を再試行", "Retry saving"), retry_requested.emit)
	panel.body.add_child(retry_button)
	cancel_button = UiKit.button(copy("取消這次通訊", "今回の通信を取り消す", "Cancel this radio"), cancel_requested.emit)
	panel.body.add_child(cancel_button)
	panel.body.add_child(KeyLegend.choices(false))
	for button: Button in [retry_button, cancel_button]:
		button.custom_minimum_size.y = 32
	for property: StringName in [&"focus_neighbor_top", &"focus_neighbor_left", &"focus_previous"]:
		retry_button.set(property, cancel_button.get_path())
		cancel_button.set(property, retry_button.get_path())
	for property: StringName in [&"focus_neighbor_bottom", &"focus_neighbor_right", &"focus_next"]:
		retry_button.set(property, cancel_button.get_path())
		cancel_button.set(property, retry_button.get_path())
	set_recovery(false)
	_focus_retry.call_deferred()


func _focus_retry() -> void:
	if is_inside_tree() and not is_queued_for_deletion():
		retry_button.grab_focus()


func set_recovery(recovery: bool) -> void:
	var cancel_had_focus := cancel_button.has_focus()
	if presentation == "skip" and not recovery:
		_message.text = copy("跳過序章沒有存到，再存一次或繼續練習。", "プロローグのスキップは未保存。再試行か練習を続ける。", "Skipping the prologue was not saved. Retry, or keep practicing.")
	elif presentation == "pickup" and not recovery:
		_message.text = copy("東西沒有存到，還在原本的地方。", "アイテムは未保存で、元の場所に残っている。", "The item was not saved and is still where it was.")
	elif presentation == "event" and not recovery:
		_message.text = copy("剛剛的事沒有存到，遊戲先暫停。", "イベントは未保存。世界は一時停止中。", "The event was not saved. The world is paused.")
	else:
		_message.text = copy("進度存好了，重新載入接著玩。", "進行状況は保存済み。読み込み直してください。", "Progress was saved. Reload to continue.") if recovery else copy("通訊沒有存到，取消的話要重聽。", "通信は未保存。取り消しても読了にならない。", "The radio was not saved. Canceling won't mark it read.")
	retry_button.text = copy("重新載入", "保存済みの進行状況を読み込む", "Reload saved progress") if recovery else copy("再存一次", "保存を再試行", "Retry saving")
	cancel_button.visible = not recovery and allow_cancel
	if presentation == "pickup":
		cancel_button.text = copy("放回", "戻す", "Leave item")
	elif presentation == "skip":
		cancel_button.text = copy("繼續練習", "練習を続ける", "Keep practicing")
	if not cancel_button.visible:
		for property: StringName in [&"focus_neighbor_top", &"focus_neighbor_bottom", &"focus_neighbor_left", &"focus_neighbor_right", &"focus_next", &"focus_previous"]:
			retry_button.set(property, retry_button.get_path())
	else:
		for property: StringName in [&"focus_neighbor_top", &"focus_neighbor_bottom", &"focus_neighbor_left", &"focus_neighbor_right", &"focus_next", &"focus_previous"]:
			retry_button.set(property, cancel_button.get_path())
			cancel_button.set(property, retry_button.get_path())
	# Hiding the focused action releases GUI focus; keep the remaining safe
	# action reachable without requiring a mouse or stealing another modal.
	if cancel_had_focus and not cancel_button.visible:
		retry_button.grab_focus()

static func copy(zh: String, ja: String, en: String) -> String:
	return ja if Story.language == "ja" else (en if Story.language == "en" else zh)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if cancel_button.visible:
			cancel_requested.emit()


func set_original_recovery() -> void:
	set_recovery(false)
	if presentation == "pickup":
		_message.text = copy("東西沒有存到，之前的進度還在。", "アイテムは未保存。元の進行状況はバックアップにある。", "The item was not saved. Your original progress is in the backup.")
	elif presentation in ["event", "skip"]:
		_message.text = copy("剛剛的事沒有存到，之前的進度還在。", "イベントは未保存。元の進行状況はバックアップにある。", "The event was not saved. Your original progress is in the backup.")
	else:
		_message.text = copy("通訊沒有存到，取消的話要重聽。", "通信は未保存。元の進行状況はバックアップにある。取り消しても読了にならない。", "The radio was not saved. Your original progress is in the backup. Canceling won't mark it read.")
	retry_button.text = copy("載入之前的進度", "元の進行状況を読み込む", "Reload original progress")

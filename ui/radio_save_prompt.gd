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
	var panel := UiPanel.new(copy("存檔", "セーブ", "Save"))
	panel.custom_minimum_size.x = 420
	center.add_child(panel)
	_message = UiKit.label("", UiKit.FS_BODY)
	_message.custom_minimum_size.x = 390
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.body.add_child(_message)
	panel.body.add_child(UiDivider.new())
	retry_button = UiKit.button(copy("再存一次", "もう一度保存する", "Try saving again"), retry_requested.emit)
	panel.body.add_child(retry_button)
	cancel_button = UiKit.button(copy("取消這次通訊", "この通信をやめる", "Cancel this call"), cancel_requested.emit)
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
		_message.text = copy("跳過序章沒有存到，再存一次或繼續練習。", "序章を飛ばしたことが保存できませんでした。もう一度保存するか、練習を続けてください。", "Skipping the prologue didn't save. Save again, or keep practicing.")
	elif presentation == "pickup" and not recovery:
		_message.text = copy("東西沒有存到，還在原本的地方。", "手に入れた物が保存できませんでした。まだ元の場所にあります。", "The item didn't save. It's still where you found it.")
	elif presentation == "event" and not recovery:
		_message.text = copy("剛剛的事沒有存到，遊戲先暫停。", "今の出来事が保存できませんでした。ゲームを止めています。", "What just happened didn't save. The game is paused.")
	else:
		_message.text = copy("進度存好了，重新載入接著玩。", "保存できました。読み込み直して続けてください。", "Your progress is saved. Reload to keep playing.") if recovery else copy("通訊沒有存到，取消的話要重聽。", "通信が保存できませんでした。やめると、もう一度聞くことになります。", "The call didn't save. If you cancel, you'll have to listen again.")
	retry_button.text = copy("重新載入", "読み込み直す", "Reload") if recovery else copy("再存一次", "もう一度保存する", "Try saving again")
	cancel_button.visible = not recovery and allow_cancel
	if presentation == "pickup":
		cancel_button.text = copy("放回", "元に戻す", "Put it back")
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
		_message.text = copy("東西沒有存到，之前的進度還在。", "手に入れた物が保存できませんでした。前の進行状況は残っています。", "The item didn't save. Your earlier progress is still there.")
	elif presentation in ["event", "skip"]:
		_message.text = copy("剛剛的事沒有存到，之前的進度還在。", "今の出来事が保存できませんでした。前の進行状況は残っています。", "What just happened didn't save. Your earlier progress is still there.")
	else:
		_message.text = copy("通訊沒有存到，取消的話要重聽。", "通信が保存できませんでした。やめると、もう一度聞くことになります。", "The call didn't save. If you cancel, you'll have to listen again.")
	retry_button.text = copy("載入之前的進度", "前の進行状況を読み込む", "Load earlier progress")

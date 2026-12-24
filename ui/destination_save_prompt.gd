extends Control
## A refused route remains an explicit, retryable operation. Automatic death or
## chapter handoffs cannot return to a finished world, so they offer retry only.
signal retry_requested
signal cancel_requested

var can_stay := true
var purpose := "area"
var retry_button: Button
var cancel_button: Button
var message: Label

func _ready() -> void:
	# 蓋住遊戲的畫面：疊在遊戲上的演出（地點標示）看到它就藏起來（UiLayers.gameplay_covered）。
	add_to_group(UiLayers.COVER_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(FocusHintBar.OWN_HINTS_GROUP)
	UiKit.fit_to_viewport(self)
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(UiStyle.color(&"panel"), 0.9)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	UiFx.dress(self, shade, true)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UiPanel.new(_copy("進度還沒存到", "まだ保存できていません", "Your progress hasn't saved yet"))
	panel.custom_minimum_size.x = 420
	center.add_child(panel)
	message = UiKit.label(_body(), UiKit.FS_BODY)
	message.custom_minimum_size.x = 390
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.body.add_child(message)
	panel.body.add_child(UiDivider.new())
	retry_button = UiKit.button(_copy("再存一次", "もう一度保存する", "Try saving again"), retry_requested.emit)
	panel.body.add_child(retry_button)
	cancel_button = UiKit.button(_copy("留在這一區", "このエリアに残る", "Stay in this area"), cancel_requested.emit)
	cancel_button.visible = can_stay
	panel.body.add_child(cancel_button)
	panel.body.add_child(KeyLegend.choices(false))
	for button: Button in [retry_button, cancel_button]:
		button.custom_minimum_size.y = 32
	for key: StringName in [&"focus_neighbor_top", &"focus_neighbor_bottom", &"focus_neighbor_left", &"focus_neighbor_right", &"focus_next", &"focus_previous"]:
		retry_button.set(key, cancel_button.get_path() if can_stay else retry_button.get_path())
		cancel_button.set(key, retry_button.get_path())
	_focus.call_deferred()

func _focus() -> void:
	if is_inside_tree() and not is_queued_for_deletion():
		retry_button.grab_focus()

func _body() -> String:
	match purpose:
		"ending":
			return _copy("這一章沒有存到，存好之後會進結算。", "この章を保存できませんでした。保存できると結果に進みます。", "This chapter didn't save. Once it does, you'll see your results.")
		"respawn":
			return _copy("復原沒有存到，原本的存檔還在。", "復元を保存できませんでした。前のセーブは残っています。", "Your restoration didn't save. Your earlier save is still there.")
		"chapter":
			return _copy("下一章沒有存到，原本的存檔還在。", "次の章を保存できませんでした。前のセーブは残っています。", "The next chapter didn't save. Your earlier save is still there.")
		"retry":
			return _copy("這次重來沒有存到，原本的存檔還在。", "やり直しを保存できませんでした。前のセーブは残っています。", "This retry didn't save. Your earlier save is still there.")
	return _copy("這一區沒有存到，原本的存檔還在。", "このエリアを保存できませんでした。前のセーブは残っています。", "This area didn't save. Your earlier save is still there.")

static func _copy(zh: String, ja: String, en: String) -> String:
	return ja if Story.language == "ja" else (en if Story.language == "en" else zh)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if can_stay:
			cancel_requested.emit()

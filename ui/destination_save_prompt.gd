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
	var panel := UiPanel.new(_copy("進度還沒存到", "進行状況を保存できませんでした", "Progress could not be saved"))
	panel.custom_minimum_size.x = 420
	center.add_child(panel)
	message = UiKit.label(_body(), UiKit.FS_BODY)
	message.custom_minimum_size.x = 390
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.body.add_child(message)
	panel.body.add_child(UiDivider.new())
	retry_button = UiKit.button(_copy("再存一次", "保存を再試行", "Retry saving"), retry_requested.emit)
	panel.body.add_child(retry_button)
	cancel_button = UiKit.button(_copy("留在這一區", "現在のエリアに留まる", "Stay in this area"), cancel_requested.emit)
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
			return _copy("這一章沒有存到，存好之後會進結算。", "章の完了記録は未保存。再試行後にリザルトへ。", "Chapter completion was not saved. Retry to see the results.")
		"respawn":
			return _copy("復原沒有存到，原本的存檔還在。", "復元は未保存。元のセーブは無事です。", "Your revival was not saved. Your original save is intact.")
		"chapter":
			return _copy("下一章沒有存到，原本的存檔還在。", "次の章は未保存。元のセーブは無事です。", "The next chapter was not saved. Your original save is intact.")
		"retry":
			return _copy("這次重來沒有存到，原本的存檔還在。", "復帰は未保存。現在のエリアと元のセーブは無事です。", "Your checkpoint return was not saved. Your area and original save are intact.")
	return _copy("這一區沒有存到，原本的存檔還在。", "エリアは未保存。現在のエリアと元のセーブは無事です。", "The area entry was not saved. Your area and original save are intact.")

static func _copy(zh: String, ja: String, en: String) -> String:
	return ja if Story.language == "ja" else (en if Story.language == "en" else zh)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if can_stay:
			cancel_requested.emit()

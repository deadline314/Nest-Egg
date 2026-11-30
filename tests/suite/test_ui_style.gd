class_name UiStyleSuite
extends TestSuite
## 介面設計語言（NE-511，design/22-living-scenes/UI_SYSTEM.md）：樣式資料與容錯、字對儀表框的對比、最小字級、共用框與按鍵帽。


func run() -> void:
	_test_data()
	_test_contrast()
	_test_min_size()
	_test_cues()
	await _test_drawing()


## 介面事件表（UI_SYSTEM.md）：每一個事件都在資料裡、觸發時通知觀察者，連續觸發受最短間隔限制。
func _test_cues() -> void:
	var expected := ["ui_cursor", "ui_confirm", "ui_back", "ui_denied", "ui_panel_open", "ui_panel_close", "ui_tab",
		"ui_notify", "ui_quest_update", "ui_pickup", "ui_weapon_switch", "ui_value_tick", "ui_save"]
	var names := UiCue.names()
	check(expected.all(func(n: String) -> bool: return names.has(n)), "every documented UI event is in the cue table")
	var heard: Array[StringName] = []
	var listener := func(cue: StringName, _source: Node) -> void: heard.append(cue)
	UiCue.connect_listener(listener)
	UiCue.fire(&"ui_quest_update")
	UiCue.fire(&"ui_quest_update")
	UiCue.disconnect_listener(listener)
	check(heard == [&"ui_quest_update"], "a cue reaches listeners once and repeats inside its minimum interval are dropped")


func _test_data() -> void:
	UiStyle.override({})
	check(UiStyle.color(&"accent") == Color("35e0ff") and UiStyle.color(&"objective") == Color("f5c84b"), "the style file provides the accent and objective roles")
	check(UiStyle.value("frame", "cut") > 0.0 and UiStyle.value("frame", "panel_alpha") >= 0.86, "instrument frames are cut and dark enough behind text")
	UiStyle.override({"colors": {"accent": "not-a-colour", "ink": 7}, "frame": {"cut": -2, "tick": 5}, "_origin": "test_ui_style_bad"})
	check(UiStyle.color(&"accent") == Color("35e0ff") and UiStyle.color(&"ink") == Color("e8f4f8"), "broken colours fall back to the built-in roles")
	check(is_equal_approx(UiStyle.value("frame", "cut"), 6.0) and is_equal_approx(UiStyle.value("frame", "tick"), 5.0), "a negative size falls back while valid fields still apply")
	UiStyle.override({})


## 文字角色疊在儀表框上、框後面是最亮的場景（純白）時，對比仍至少 4.5:1；危險色只用在記號，不當內文。
func _test_contrast() -> void:
	var under := Typography.blend(UiStyle.color(&"panel"), UiStyle.value("frame", "panel_alpha"), Color.WHITE)
	for role: StringName in [&"ink", &"muted", &"accent", &"objective"]:
		var ratio := Typography.contrast_ratio(UiStyle.color(role), under)
		check(ratio >= 4.5, "%s text on an instrument frame over a white scene has contrast %.2f (at least 4.5)" % [role, ratio])
	var cap_under := UiStyle.keycap_color("fill")
	check(Typography.contrast_ratio(UiStyle.color(&"ink"), cap_under) >= 7.0, "keycap labels read clearly on the keycap")


## 最小字級：外文小標與說明小字不小於 9（720p 18 像素）。
func _test_min_size() -> void:
	check(Typography.base_size(&"label") >= 9 and Typography.base_size(&"caption") >= 9, "the smallest UI text is at least 9 design pixels (18 px at 720p)")


func _test_drawing() -> void:
	var canvas := _Probe.new()
	runner.add_child(canvas)
	await frames(2)
	check(canvas.drawn, "the shared instrument frame and keycap draw without errors")
	var size := Keycap.size_of("E", UiKit.font(), UiKit.FS_BODY)
	check(size.x >= size.y - 0.01 and size.y > 0.0, "a single-letter keycap is at least square")
	canvas.queue_free()
	await frames(1)


class _Probe extends Control:
	var drawn := false

	func _draw() -> void:
		UiStyle.panel(self, Rect2(4, 4, 120, 24), &"objective", 1.0, true, 0.5)
		Keycap.draw(self, Rect2(4, 40, 16, 14), "E", UiKit.font(), UiKit.FS_BODY)
		drawn = true

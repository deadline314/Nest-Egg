class_name SoundLabStageDock
extends VBoxContainer
## 實驗室右側的畫面舞台：遊戲真實畫面、目前情境、速度、實際響了哪些聲音；換彈時間軸平常收起，演換彈情境時自動打開。
## 其他分頁用 play_scene() 在這裡執行情境；位置分頁還能用 preview 暫時把某個位置的聲音換成備選素材。

const IDLE_TEXT := "按「看畫面」在這裡演一次"

var lab: SoundLab
var stage: SoundStage
var reload_editor: SoundLabReloadEditor
var _scene_label: Label
var _tip_label: Label
var _heard_label: Label
var _speed_slider: HSlider
var _speed_label: Label
var _free_play: CheckBox
var _content: SoundLabRatioSplit
var _view: AspectRatioContainer
var _timeline: ScrollContainer
var _timeline_button: Button
## 聲音 id → 位置名稱：把響過的聲音寫成看得懂的名字。
var _names: Dictionary[String, String] = {}


func _init(p_lab: SoundLab) -> void:
	lab = p_lab
	custom_minimum_size = Vector2(400, 0)


func _ready() -> void:
	for slot: Dictionary in lab.catalog.slots:
		_names[str(slot["target"])] = str(slot["name"])
	_content = SoundLabRatioSplit.new()
	_content.vertical = true
	_content.setup(lab.layout, "stage_timeline_rows", 0.62, "拖動調整換彈時間軸的高度")
	add_child(_content)
	var view := VBoxContainer.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(view)
	_view = AspectRatioContainer.new()
	_view.ratio = 16.0 / 9.0
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(_view)
	resized.connect(_fit_view)
	stage = SoundStage.new()
	stage.scene_started.connect(_on_scene_started)
	stage.scene_finished.connect(_on_scene_finished)
	stage.sound_recorded.connect(func(_id: StringName) -> void: _update_heard())
	_view.add_child(stage)
	_scene_label = SoundLabTheme.label(IDLE_TEXT)
	_scene_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	view.add_child(_scene_label)
	_tip_label = SoundLabTheme.paragraph("")
	view.add_child(_tip_label)
	_heard_label = SoundLabTheme.paragraph("", SoundLabTheme.ink())
	_heard_label.mouse_filter = Control.MOUSE_FILTER_STOP
	view.add_child(_heard_label)
	var speed := HBoxContainer.new()
	view.add_child(speed)
	speed.add_child(SoundLabTheme.label("速度"))
	_speed_slider = SoundLabTheme.slider(SoundStage.MIN_SPEED, 1.0, 0.05, "拖動放慢畫面和聲音")
	_speed_slider.value = 1.0
	_speed_slider.value_changed.connect(_on_speed_changed)
	speed.add_child(_speed_slider)
	_speed_label = SoundLabTheme.label("1.00×")
	speed.add_child(_speed_label)
	var tools := SoundLabTheme.flow(view)
	tools.add_child(SoundLabTheme.button("停止", stop, "停止畫面和聲音"))
	tools.add_child(SoundLabTheme.button("重置場地", reset_arena, "清掉敵人，把玩家放回起點"))
	_timeline_button = SoundLabTheme.button("換彈時間軸", func() -> void: show_timeline(not _timeline.visible), "打開或收起換彈時間軸", SoundLabTheme.SEGMENT)
	_timeline_button.toggle_mode = true
	tools.add_child(_timeline_button)
	_free_play = CheckBox.new()
	_free_play.text = "自己操作"
	_free_play.tooltip_text = "用遊戲的按鍵控制畫面裡的玩家"
	_free_play.toggled.connect(func(on: bool) -> void: stage.set_free_play(on))
	tools.add_child(_free_play)
	_timeline = ScrollContainer.new()
	_timeline.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_timeline.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_timeline.custom_minimum_size = Vector2(0, 160)
	_timeline.visible = false
	_content.add_child(_timeline)
	reload_editor = SoundLabReloadEditor.new(lab)
	reload_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline.add_child(reload_editor)


## 畫面依欄寬保持 16:9，但最多佔欄高的一半多一點，下面的說明與控制項才放得下。
func _fit_view() -> void:
	_view.custom_minimum_size.y = roundf(minf(size.x * 9.0 / 16.0, size.y * 0.55))


func show_timeline(on: bool) -> void:
	_timeline.visible = on
	_timeline_button.set_pressed_no_signal(on)


## 顯示或隱藏整個舞台欄；隱藏時不繪圖也不接受情境。
func set_shown(on: bool) -> void:
	visible = on
	stage.set_active(on)


func _on_speed_changed(value: float) -> void:
	stage.speed = value
	_speed_label.text = "%.2f×" % stage.speed


## 在畫面執行一個情境（preview：{音效 id: 預聽串流} 暫時取代那些聲音）。回傳是否完整跑完。
func play_scene(scene_id: String, preview: Dictionary = {}) -> bool:
	var scene := stage.scenes.scene(scene_id)
	if not scene.is_empty() and str(scene.get("action", "")) == "reload":
		show_timeline(true)
		reload_editor.set_weapon(str((scene.get("params", {}) as Dictionary).get("weapon", reload_editor.weapon_id)))
	return await stage.run_scene(scene_id, preview)


func stop() -> void:
	stage.stop()
	lab.notify("已停止。")


## 換到別的位置：停掉還在演的情境，清掉上一個情境的文字。
func leave_scene() -> void:
	if stage.running:
		stage.stop()
	_scene_label.text = IDLE_TEXT
	_tip_label.text = ""
	_heard_label.text = ""
	_heard_label.tooltip_text = ""


func reset_arena() -> void:
	stage.stop()
	await stage.arena.build()
	lab.notify("場地已重置。")


func _on_scene_started(scene_id: String) -> void:
	var scene := stage.scenes.scene(scene_id)
	_scene_label.text = "正在演：%s" % str(scene.get("name", scene_id))
	_tip_label.text = str(scene.get("tip", ""))
	_update_heard()


func _on_scene_finished(scene_id: String) -> void:
	var scene := stage.scenes.scene(scene_id)
	_scene_label.text = "演完了：%s" % str(scene.get("name", scene_id))
	_update_heard()


## 這次實際響過的聲音（遊戲自己播出的，依第一次出現的順序）；編號放在滑鼠說明裡。
func _update_heard() -> void:
	var heard := stage.recorded_unique()
	var names := PackedStringArray()
	for id in heard:
		names.append(_names.get(id, id))
	_heard_label.text = "響過：%s" % "、".join(names) if not heard.is_empty() else ""
	_heard_label.tooltip_text = "\n".join(heard)

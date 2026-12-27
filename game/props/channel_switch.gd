class_name ChannelSwitch
extends MechanismSwitch
## 頻道開關：切換時通知同頻道的閘門與升降梯（EventBus.mechanism_toggled）。
## 同頻道的機關在畫面上時，它動起來的聲音與畫面就是回饋，不另外出字；都在畫面外才出一句「X：啟動」。


const ACTIVATED: Dictionary[String, String] = {
	"en": "%s activated.",
	"ja": "%s：起動",
}
const DEACTIVATED: Dictionary[String, String] = {
	"en": "%s deactivated.",
	"ja": "%s：停止",
}


## 只通一下的開關（NE-706）還要多久跳回來。
var _reset_in := 0.0
## 掛在牆上的電箱自己照亮四周：能推是亮的，跳掉之後暗著等復歸。
var _light: PointLight2D


func _ready() -> void:
	super()
	if data != null and data.resets_after > 0.0:
		EventBus.mechanism_toggled.connect(_on_channel)
		_light = LightKit.create_point_light(data.color, 70.0, 0.7, false, false)
		_light.position = _status_rect().get_center()
		add_child(_light)
		if _prompt != null:
			_prompt.offset.y = _art_rect().position.y - 26.0  # 電箱掛得高，字放在她頭上，不用拉線指回去


func _physics_process(delta: float) -> void:
	super(delta)
	if _light != null:
		_light.color = _status_color()
		_light.energy = 0.7 if _reset_in <= 0.0 else 0.25
	if _reset_in > 0.0:
		_reset_in -= delta
		if _reset_in <= 0.0:
			active = false
			_sync_art()
			_refresh_prompt()
			Sfx.play(&"switch", -10.0)


func _on_channel(channel: StringName, is_active: bool) -> void:
	if channel == data.channel and is_active:
		active = true
		_reset_in = data.resets_after
		_sync_art()
		_refresh_prompt()


## 通電中、還沒跳回來時再按沒有用：把手動不了，喀一聲。
func toggle() -> void:
	if _reset_in > 0.0:
		_cooldown = TOGGLE_COOLDOWN
		Sfx.play(&"empty", -8.0)
		return
	super()


func _hint_text() -> String:
	return "" if _reset_in > 0.0 else super()


func capture_state() -> Variant:
	return false if data.resets_after > 0.0 else super()


func _art_prefix() -> StringName:
	return &"power_switch" if data.resets_after > 0.0 else super()


## 只通一下的是掛在牆上胸口高的電箱。
func _art_rect() -> Rect2:
	return Rect2(-11, -48, 22, 28) if data.resets_after > 0.0 else super()


func _status_rect() -> Rect2:
	return Rect2(-2, -34, 4, 2) if data.resets_after > 0.0 else super()


func _status_color() -> Color:
	return Palette.DANGER if data.resets_after > 0.0 and active else super()


func _apply(is_active: bool, silent: bool) -> void:
	if silent:
		return
	EventBus.mechanism_toggled.emit(data.channel, is_active)
	if data.resets_after > 0.0 or _target_on_screen():
		return
	var status := StoryLocale.optional_text(ACTIVATED, Story.language, "%s：啟動") if is_active \
		else StoryLocale.optional_text(DEACTIVATED, Story.language, "%s：關閉")
	EventBus.toast_requested.emit(status % data.display_name_for(Story.language))


## 這個開關帶動的機關（同頻道的閘門、升降梯、輸送帶…，以及謎題房因它打開的出口）有沒有任何一個在畫面上。
func _target_on_screen() -> bool:
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
	var channels := {data.channel: true}
	for room: PuzzleRoom in get_tree().get_nodes_in_group(PuzzleRoom.GROUP):
		if room.data.solve_states.has(data.channel) and room.data.open_channel != &"":
			channels[room.data.open_channel] = true
	for node in get_tree().get_nodes_in_group(WorldState.GROUP):
		var placed := node as Node2D
		if placed == null or node is MechanismSwitch:
			continue
		var mechanism: Variant = node.get(&"data")
		if not (mechanism is MechanismData) or not channels.has((mechanism as MechanismData).channel):
			continue
		var extent := Vector2((mechanism as MechanismData).size_tiles) * 16.0  # 原點在底邊中點
		if view.intersects(Rect2(placed.global_position - Vector2(extent.x * 0.5, extent.y), extent)):
			return true
	return false

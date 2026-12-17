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


func _apply(is_active: bool, silent: bool) -> void:
	if silent:
		return
	EventBus.mechanism_toggled.emit(data.channel, is_active)
	if _target_on_screen():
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

class_name PowerSwitch
extends MechanismSwitch
## 電力開關：切斷（active = true）或恢復所在區域的電力。斷電的區域熄燈，雷射柵欄、砲台與升降梯停擺。
## 區域範圍由 MechanismData.power_range_tiles 決定；啟動時向電力網登記。


const RESTORE_HINT: Dictionary[String, String] = {
	"en": "{interact} Restore power and rearm security.",
	"ja": "{interact} 電源を復旧：照明と警備が再起動する",
}
const POWER_CUT: Dictionary[String, String] = {
	"en": "Power cut. Lights and security are offline.",
	"ja": "電源を遮断。照明と警備が停止した。",
}
## 掛牆電箱往上找天花板的距離（像素）。
const CONDUIT_REACH := 320.0
const POWER_RESTORED: Dictionary[String, String] = {
	"en": "Power restored.",
	"ja": "電源が復旧した。",
}


func _ready() -> void:
	super._ready()
	if data == null:
		return
	var grid := PowerGrid.of(self)
	if grid == null:
		push_warning("[PowerSwitch] 找不到電力網，開關不會有作用：%s" % state_key())
		return
	grid.register_zone(data.channel, cell.x - data.power_range_tiles.x, cell.x + data.power_range_tiles.y + 1, data.blackout_profile)
	_add_conduit.call_deferred()


## 掛在牆上、腳下沒有地面的電箱（NE-563 的升降梯控制箱）：從箱頂拉一條電線管到天花板，看得出是固定在那裡的。
func _add_conduit() -> void:
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var space := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -2), global_position + Vector2(0, 4), Layers.WORLD)
	if not space.intersect_ray(query).is_empty():
		return
	var top := Vector2(0, _art_rect().position.y)
	query.from = global_position + top
	query.to = query.from + Vector2(0, -CONDUIT_REACH)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		push_warning("[PowerSwitch] %s 腳下沒有地面、上方 %d 像素內也沒有天花板，電箱會浮在空中" % [state_key(), CONDUIT_REACH])
		return
	var conduit := Line2D.new()
	conduit.points = PackedVector2Array([top, to_local(hit["position"] as Vector2)])
	conduit.width = 3.0
	conduit.default_color = Palette.TERRAIN_EDGE
	conduit.z_index = -1
	add_child(conduit)


func _hint_text() -> String:
	if active:
		return StoryLocale.optional_text(RESTORE_HINT, Story.language, "{interact} 恢復供電：照明與保全重新啟動")
	return super._hint_text()


func _apply(is_active: bool, silent: bool) -> void:
	var grid := PowerGrid.of(self)
	if grid == null:
		return
	grid.set_zone_powered(data.channel, not is_active, silent)
	if silent:
		return
	# 射得到的電箱是謎題的一部分（NE-563）：熄燈、停下的升降梯與門鎖就是回饋，不另外出字。
	if not data.shootable:
		var notice := StoryLocale.optional_text(POWER_CUT, Story.language, "電力已切斷：區域熄燈、保全停擺") if is_active \
			else StoryLocale.optional_text(POWER_RESTORED, Story.language, "電力恢復")
		EventBus.toast_requested.emit(notice)
	Sfx.play(&"power_down" if is_active else &"power_up", -2.0)


func _art_prefix() -> StringName:
	return &"power_switch"


func _art_rect() -> Rect2:
	return Rect2(-11, -28, 22, 28)


func _status_rect() -> Rect2:
	return Rect2(-2, -14, 4, 2)


func _status_color() -> Color:
	return Palette.DANGER if active else Palette.CYAN

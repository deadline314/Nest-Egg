class_name ConsumablePickup
extends Pickup
## 消耗品道具：放進背包；已達攜帶上限時保留在原地，旁邊寫出原因。

var item: ConsumableData
var _full_notified := false


func configure(p_item: ConsumableData) -> void:
	item = p_item


func hint_text() -> String:
	if item == null:
		return ""
	return _describe(item.display_name_for(Story.language), item.description_for(Story.language))


func _ready() -> void:
	if item == null:
		push_error("[ConsumablePickup] 未指定 ConsumableData，已移除。")
		queue_free()
		return
	super._ready()
	body_exited.connect(func(_body: Node2D) -> void:
		if _full_notified:
			_full_notified = false
			_restore_hint())


func _apply(player: Player) -> bool:
	if player.consumables.add(item):
		var gained := _pickup_text("picked") % item.display_name_for(Story.language)
		var count := _pickup_text("count") % [player.consumables.count(item.id), item.max_carry]
		EventBus.pickup_notice_requested.emit(gained + count, kind())
		return true
	if not _full_notified:
		_full_notified = true
		_refuse(_pickup_text("full") % [item.display_name_for(Story.language), item.limit_text(Story.language)])
	return false


func kind() -> StringName:
	return PickupKind.of_icon(item.icon)


func _wanted(player: Player) -> bool:
	return not player.consumables.is_full(item)


func _fx_color() -> Color:
	return item.color if item != null else Palette.CYAN


func _draw_icon() -> void:
	if _draw_world_sprite(item.icon):
		return
	draw_rect(Rect2(-3, -6, 6, 11), Color(Palette.UI_PANEL, 0.9))


func _draw_fallback_emission(canvas: Node2D) -> void:
	var glow := LightKit.glow(item.color, 1.8 + 0.4 * sin(_time * 6.0))
	var body := Rect2(-3, -6, 6, 11)
	canvas.draw_rect(body, glow, false, 1.0)
	if item.restores_guard:
		# 電池：上方電極與中間的閃電。
		canvas.draw_rect(Rect2(-1.5, -8, 3, 2), glow)
		canvas.draw_polyline(PackedVector2Array([Vector2(1, -4), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 4)]), glow, 1.0)
	else:
		# 醫療針：針頭與藥劑。
		canvas.draw_line(Vector2(0, -6), Vector2(0, -9), glow, 1.0)
		canvas.draw_rect(Rect2(-2, -2, 4, 6), Color(glow, 0.8))

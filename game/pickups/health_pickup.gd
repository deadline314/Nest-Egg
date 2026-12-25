class_name HealthPickup
extends Pickup
## 回復道具：回復生命（滿血時不會被吃掉）。

const HEAL_AMOUNT := 2
const COPY: Dictionary[String, String] = {"en": "Armor repaired +%d", "ja": "装甲を修復 +%d"}


func hint_text() -> String:
	return StoryLocale.optional_text(COPY, Story.language, "修復裝甲 +%d") % HEAL_AMOUNT


func _apply(player: Player) -> bool:
	var gained := player.health.heal(HEAL_AMOUNT)
	if gained <= 0:
		return false
	EventBus.pickup_notice_requested.emit(StoryLocale.optional_text(COPY, Story.language, "修復裝甲 +%d") % gained, kind())
	return true


func kind() -> StringName:
	return PickupKind.SUPPLY


func _wanted(player: Player) -> bool:
	return player.health.current < player.health.max_health


func _fx_color() -> Color:
	return Palette.NEON_GREEN


func _fx_kind() -> StringName:
	return &"heal"


func _draw_icon() -> void:
	if _draw_world_sprite("repair_pack"):
		return
	draw_rect(Rect2(-5, -5, 10, 10), Color(Palette.UI_PANEL, 0.9))


func _draw_fallback_emission(canvas: Node2D) -> void:
	var glow := LightKit.glow(Palette.CYAN, 1.8 + 0.4 * sin(_time * 6.0))
	canvas.draw_rect(Rect2(-5, -5, 10, 10), glow, false, 1.0)
	canvas.draw_line(Vector2(-3, 0), Vector2(3, 0), glow, 2.0)
	canvas.draw_line(Vector2(0, -3), Vector2(0, 3), glow, 2.0)

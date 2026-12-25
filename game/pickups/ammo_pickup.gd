class_name AmmoPickup
extends Pickup
## 彈藥：補手上那把武器的備彈；手上的不吃備彈時，補身上最缺的那一把。都滿了就留在原地。

const COPY: Dictionary[String, String] = {"en": "%s ammo +%d", "ja": "%sの弾薬 +%d"}


func _apply(player: Player) -> bool:
	var slot := player.loadout.ammo_slot()
	var gained := player.loadout.refill_slot(slot, SupplyDrops.config()["ammo_refill"])
	if gained <= 0:
		return false
	EventBus.pickup_notice_requested.emit(_pickup_text("picked") % (StoryLocale.optional_text(COPY, Story.language, "%s的彈藥 +%d")
			% [player.loadout.weapon_in(slot).display_name_for(Story.language), gained]), kind())
	return true


func kind() -> StringName:
	return PickupKind.AMMO


func _wanted(player: Player) -> bool:
	return player.loadout.ammo_ratio(player.loadout.ammo_slot()) < 1.0


func _fx_color() -> Color:
	return Palette.WARNING


func _draw_icon() -> void:
	if not _draw_world_sprite("ammo_box"):
		draw_rect(Rect2(-6, -5, 12, 9), Color(Palette.UI_PANEL, 0.9))


func _draw_fallback_emission(canvas: Node2D) -> void:
	canvas.draw_rect(Rect2(-6, -5, 12, 9), LightKit.glow(Palette.WARNING, 1.4), false, 1.0)

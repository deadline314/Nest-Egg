class_name WeaponPickup
extends Pickup
## 武器道具：裝進特殊武器欄並補滿彈藥。
## 撿到的武器同時寫進檢查點的裝備（NE-433）：持久區域裡撿過的道具不會再出現，
## 所以退回撿到之前的檢查點時，重來也要帶著這把槍，不能就此弄丟。
## 章節拿到的新槍不走這裡，走架上拿起的 WeaponGrantStation。
## 拿著槍時撿到近戰武器只收進背包，手上的槍不換，另外提示怎麼換過去（NE-637）。

const SWITCH_HINT: Dictionary[String, String] = {"zh": "{weapon_next} 換成%s", "ja": "{weapon_next} %sに持ち替える", "en": "{weapon_next} Switch to the %s"}

var weapon: WeaponData


func configure(p_weapon: WeaponData) -> void:
	weapon = p_weapon


func hint_text() -> String:
	if weapon == null:
		return ""
	return _describe(weapon.display_name_for(Story.language), weapon.description_for(Story.language))


func hint_detail() -> String:
	return WeaponNote.KEY + weapon.special_for(Story.language) if weapon != null and not weapon.special_for(Story.language).is_empty() else ""


func _ready() -> void:
	if weapon == null:
		push_error("[WeaponPickup] 未指定 WeaponData，已移除。")
		queue_free()
		return
	super._ready()


func _apply(player: Player) -> bool:
	var keeps_gun := weapon.is_melee() and not player.holds_melee_weapon()
	var slot := player.loadout.equip(weapon, not keeps_gun)
	GameState.keep_weapon(weapon, player.loadout.weapon_in(Loadout.PRIMARY))
	EventBus.pickup_notice_requested.emit(_pickup_text("picked") % weapon.display_name_for(Story.language), kind())
	if keeps_gun and slot != player.loadout.active_slot:
		EventBus.weapon_acquired.emit(slot, SWITCH_HINT.get(Story.language, SWITCH_HINT["zh"]) % weapon.short_name_for(Story.language))
	return true


func kind() -> StringName:
	return PickupKind.IRON


func _fx_color() -> Color:
	return weapon.color if weapon != null else Palette.CYAN


func _fx_kind() -> StringName:
	return &"weapon"


func _draw_icon() -> void:
	if _draw_world_sprite(world_icon_key()):
		return
	if weapon.is_melee():
		_draw_melee_icon()
		return
	draw_colored_polygon(PackedVector2Array([Vector2(0, -7), Vector2(7, 0), Vector2(0, 7), Vector2(-7, 0)]),
			Color(Palette.UI_PANEL, 0.9))



func world_icon_key() -> String:
	if weapon == null:
		return ""
	return str(weapon.id) if weapon.is_melee() else weapon.visual_id


## 近戰武器：同樣的菱形底座，中間放斜擺的武器剪影。
func _draw_melee_icon() -> void:
	var frame := PackedVector2Array([Vector2(0, -8), Vector2(8, 0), Vector2(0, 8), Vector2(-8, 0), Vector2(0, -8)])
	draw_colored_polygon(frame, Color(Palette.UI_PANEL, 0.9))
	var scaled := minf(1.0, 11.0 / maxf(6.0, weapon.melee_length))
	draw_set_transform(Vector2(-4, 4), -PI * 0.25, Vector2.ONE * scaled)
	MeleeArt.draw(self, Vector2.ZERO, Vector2.RIGHT, weapon, 1.6)
	draw_set_transform(Vector2.ZERO)


func _draw_fallback_emission(canvas: Node2D) -> void:
	if weapon == null:
		return
	var glow := LightKit.glow(weapon.color, 1.8 + 0.5 * sin(_time * 5.0))
	var radius := 8.0 if weapon.is_melee() else 7.0
	canvas.draw_polyline(PackedVector2Array([Vector2(0, -radius), Vector2(radius, 0), Vector2(0, radius), Vector2(-radius, 0), Vector2(0, -radius)]), glow, 1.0)
	if not weapon.is_melee():
		canvas.draw_line(Vector2(-3, 0), Vector2(4, 0), glow, 2.0)
		canvas.draw_circle(Vector2(4, 0), 1.5, glow)

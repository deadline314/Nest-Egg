class_name WeaponPickup
extends Pickup
## 武器道具：裝進特殊武器欄並補滿彈藥。
## 撿到的武器同時寫進檢查點的裝備（NE-433）：在持久區域裡撿過的道具不會再出現，
## 所以死在撿到之前的檢查點時，重來也要帶著這把槍，不能就此弄丟。
## 章節武器取得（WeaponGrantData）：劇情旗標成立前藏著、撿不到；第一次拿到時給一句引導。

## 旗標成立後淡入的秒數。
const REVEAL_TIME := 0.6

var weapon: WeaponData
## 章節武器取得的資料；一般的武器拾取是 null。
var grant: WeaponGrantData


func configure(p_weapon: WeaponData, p_grant: WeaponGrantData = null) -> void:
	weapon = p_weapon
	grant = p_grant


func hint_text() -> String:
	if weapon == null:
		return ""
	return _describe(weapon.display_name_for(Story.language), weapon.description_for(Story.language))


func _ready() -> void:
	if weapon == null:
		push_error("[WeaponPickup] 未指定 WeaponData，已移除。")
		queue_free()
		return
	super._ready()
	if is_waiting():
		visible = false
		set_deferred(&"monitoring", false)
		GameState.flag_changed.connect(_on_flag_changed)


## 還在等劇情旗標（看不到、撿不到）。
func is_waiting() -> bool:
	return grant != null and grant.requires_flag != &"" and not GameState.has_flag(grant.requires_flag)


func _on_flag_changed(flag: StringName, _value: Variant) -> void:
	if grant == null or flag != grant.requires_flag or is_waiting() or visible:
		return
	visible = true
	set_deferred(&"monitoring", true)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, REVEAL_TIME)


func _apply(player: Player) -> bool:
	if is_waiting():
		return false
	var first_time := player.loadout.find_slot(weapon.id) < 0
	player.loadout.equip(weapon)
	GameState.keep_weapon(weapon, player.loadout.weapon_in(Loadout.PRIMARY))
	EventBus.pickup_notice_requested.emit(_pickup_text("picked") % weapon.display_name_for(Story.language))
	if first_time and grant != null:
		var hint := grant.hint_for(Story.language)
		if not hint.is_empty():
			EventBus.toast_requested.emit(InputBindings.format(hint))
	return true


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

class_name AmmoRing
extends Control
## 動態 HUD：準星旁的換彈進度弧與提示。彈匣本身改由主角身旁的 AmmoTray 顯示（見 ammo_tray.gd）。
## 換彈時弧形顯示進度並標示 RELOAD；彈匣與備彈都打光時顯示 EMPTY；換武器時在準星旁短暫顯示武器代號。
## 彈量、備彈等數值仍在這裡維護（測試與其他介面讀取），只是不再畫彈匣計量與數字。

const RADIUS := 14.0
const ARC_FROM := deg_to_rad(-55.0)
const ARC_TO := deg_to_rad(55.0)
const ARC_WIDTH := 2.5
const LOW_RATIO := 0.25
const NAME_TIME := 1.1
const EMPTY_TIME := 0.9
const DONE_TIME := 0.22
const RELOAD_TEXT_OFFSET := Vector2(-16, 25)
const RELOAD_TEXT_SIZE := 8
## 低彈提示：按鍵與字並排，中心在準星正下方這麼遠；離畫面邊緣至少留這麼多。
const HINT_DROP := 30.0
const HINT_GAP := 4.0
const HINT_EDGE := 6.0

var presence := HudPresence.new()
var weapon_name := ""
var ammo := 0
var max_ammo := 0
## -1 代表無限。
var reserve := 0
var ammo_per_shot := 1
var weapon_color := UiStyle.color(&"accent")
var is_energy := false

var _player_ref := PlayerRef.new()
var _reduce_motion := false
var _reduce_pulses := false
var _flash_scale := 1.0
var _weapon_id: StringName = &""
var _has_mag := false
var _point := Vector2.ZERO
var _time := 0.0
var _name_left := 0.0
var _empty_left := 0.0
var _reload_progress := 0.0
var _reloading := false
var _done_left := 0.0
var _hint_key := ""
var _hint_text := ""
var _hint_size := Vector2.ZERO
var _measured_label := ""
var _measured_width := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	presence.idle_alpha = 1.0
	EventBus.player_loadout_changed.connect(_on_loadout_changed)
	EventBus.reload_completed.connect(func() -> void: _done_left = DONE_TIME)
	InputBindings.bindings_changed.connect(_refresh_reload_hint)
	_refresh_reload_hint()
	_sync_display()
	Settings.display_changed.connect(_sync_display)
	PromptLayout.add_obstacle(self, _prompt_obstacle_rect)


func _sync_display() -> void:
	_reduce_motion = Settings.get_reduce_ui_motion()
	_flash_scale = Settings.flash_scale()
	_reduce_pulses = _reduce_motion or _flash_scale < 1.0
	queue_redraw()


func is_showing_ammo() -> bool:
	return _has_mag


func is_low() -> bool:
	return _has_mag and float(ammo) / float(maxi(1, max_ammo)) <= LOW_RATIO


func _refresh_reload_hint() -> void:
	_hint_key = InputBindings.primary_label(&"reload")
	_hint_text = NoticeText.of(&"reload")
	var cap := Keycap.size_of(_hint_key)
	_hint_size = Vector2(cap.x + HINT_GAP + UiKit.font().get_string_size(_hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY).x, cap.y)
	queue_redraw()


## 低彈提示佔的範圍；準星靠近畫面邊緣時往內讓，字不會被切掉。
func _hint_rect() -> Rect2:
	var at := _point + Vector2(-_hint_size.x * 0.5, HINT_DROP - _hint_size.y * 0.5)
	var edge := Vector2.ONE * HINT_EDGE
	return Rect2(at.clamp(edge, (get_viewport_rect().size - _hint_size - edge).max(edge)), _hint_size)


func _draw_low_hint(alpha: float) -> void:
	var rect := _hint_rect()
	var cap := Keycap.size_of(_hint_key)
	Keycap.draw(self, Rect2(rect.position, cap), _hint_key, alpha)
	var baseline := rect.get_center().y + UiKit.FS_BODY * 0.36
	_shadowed(Vector2(rect.position.x + cap.x + HINT_GAP, baseline), _hint_text, UiKit.FS_BODY, Color(UiStyle.color(&"ink"), alpha))


## 角落儀表（HudRules.corner_layout）已經顯示武器名與換彈進度，準星旁只留弧線與按鍵提示。
static func _corner_instruments() -> bool:
	return HudRules.corner_layout()


func _reload_label() -> String:
	return "RECHARGE" if is_energy else "RELOAD"


func _show_low_hint() -> bool:
	return _done_left <= 0.0 and not _reloading and is_low() and ammo > 0 and reserve != 0


func _prompt_obstacle_rect() -> Rect2:
	if not is_visible_in_tree() or presence.alpha <= 0.01 or not _has_mag:
		return Rect2()
	var to_world := get_viewport().get_canvas_transform().affine_inverse()
	if _show_low_hint():
		return to_world * _hint_rect().merge(Rect2(_point - Vector2(RADIUS, RADIUS), Vector2.ONE * RADIUS * 2.0))
	var label := _reload_label() if _reloading and not _corner_instruments() else ""
	if label.is_empty():
		return Rect2()
	if label != _measured_label:
		_measured_label = label
		_measured_width = UiKit.font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, RELOAD_TEXT_SIZE).x
	var box := Rect2(_point + Vector2(RELOAD_TEXT_OFFSET.x - 2, -16),
			Vector2(maxf(36.0, _measured_width + 4.0), RELOAD_TEXT_OFFSET.y + 18.0))
	return to_world * box


func _process(delta: float) -> void:
	var cinematic := Story.is_cinematic_active()
	if get_tree().paused and not cinematic:
		return
	_time += delta
	_name_left = maxf(0.0, _name_left - delta)
	_empty_left = maxf(0.0, _empty_left - delta)
	_done_left = maxf(0.0, _done_left - delta)
	var player := _player_ref.get_player(get_tree())
	var hidden := cinematic or player == null or player.is_dead() or player.mounted_vehicle != null
	presence.update(delta, false, true, hidden or not (_has_mag or _name_left > 0.0 or _empty_left > 0.0))
	if player != null:
		_point = get_viewport().get_canvas_transform() * player.aim_point
		_sync_reload_state(player.loadout)
	queue_redraw()


func _sync_reload_state(loadout: Loadout) -> void:
	var reloading := loadout != null and loadout.is_reloading()
	if reloading and not _reloading:
		_done_left = 0.0
	_reloading = reloading
	_reload_progress = loadout.reload_progress() if _reloading else 0.0


func _on_loadout_changed(loadout: Loadout) -> void:
	var weapon := loadout.active_weapon() if loadout != null else null
	var new_id: StringName = weapon.id if weapon != null else &""
	var slot := loadout.active_slot if loadout != null else -1
	var new_ammo := loadout.mag_in(slot) if weapon != null else 0
	if new_id != _weapon_id:
		_done_left = 0.0
		# 有限彈藥武器打光後會自動切回主武器：顯示「EMPTY」。
		var previous_slot := loadout.find_slot(_weapon_id) if loadout != null else -1
		if _has_mag and previous_slot >= 0 and loadout.mag_in(previous_slot) == 0 and loadout.reserve_in(previous_slot) == 0:
			_empty_left = EMPTY_TIME
		if weapon != null and _weapon_id != &"":
			_name_left = NAME_TIME
		presence.poke()
	_weapon_id = new_id
	_has_mag = weapon != null and weapon.has_magazine()
	ammo = new_ammo
	reserve = loadout.reserve_in(slot) if weapon != null else 0
	if weapon != null:
		weapon_name = weapon.short_name_for(Story.language)
		max_ammo = weapon.magazine_size
		ammo_per_shot = maxi(1, weapon.ammo_per_shot)
		weapon_color = weapon.color
		is_energy = weapon.is_energy
	# PromptLayout can query clearance immediately after receiving changed ammunition.
	_sync_reload_state(loadout)
	queue_redraw()


func _draw() -> void:
	var alpha := presence.alpha
	if alpha <= 0.01:
		return
	var p := _point
	if _has_mag and _reloading:
		_draw_reload_arc(p, _reload_progress, LightKit.glow(UiStyle.color(&"ink"), 1.6), alpha)
		if not _corner_instruments():
			var label_alpha := 1.0 if _reduce_pulses else 0.7 + 0.3 * sin(_time * 12.0)
			_shadowed(p + RELOAD_TEXT_OFFSET, _reload_label(), RELOAD_TEXT_SIZE,
					Color(LightKit.glow(UiStyle.color(&"ink"), 1.5), label_alpha * alpha))
	elif _has_mag and _done_left > 0.0:
		# Keep the filled arc in place while changing its colour and fading it away.
		var intensity := lerpf(1.0, 2.2, _flash_scale)
		_draw_reload_arc(p, 1.0, LightKit.glow(UiStyle.color(&"accent"), intensity), _done_left / DONE_TIME * alpha)
	elif _show_low_hint():
		_draw_low_hint(alpha)
	if _name_left > 0.0 and not _corner_instruments():
		var k := minf(1.0, _name_left / 0.3)
		var offset := -10.0 if _reduce_motion else -10.0 + 3.0 * (1.0 - k)
		_shadowed(p + Vector2(RADIUS + 5.0, offset), weapon_name, 8, Color(LightKit.glow(weapon_color, 1.4), k * alpha))
	if _empty_left > 0.0:
		var k := _empty_left / EMPTY_TIME
		var flicker := 1.0 if _reduce_pulses else 0.6 + 0.4 * signf(sin(_time * 30.0))
		_shadowed(p + Vector2(-14, 36), "EMPTY", 9, Color(LightKit.glow(UiStyle.color(&"danger"), 1.8), k * flicker * alpha))


func _shadowed(pos: Vector2, text: String, size: int, color: Color) -> void:
	draw_string(UiKit.font(), pos + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.7 * color.a))
	draw_string(UiKit.font(), pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## 換彈進度弧：由下往上填滿。
func _draw_reload_arc(p: Vector2, progress: float, fill: Color, alpha: float) -> void:
	draw_arc(p, RADIUS, ARC_FROM, ARC_TO, 24, Color(0, 0, 0, 0.5 * alpha), ARC_WIDTH + 2.0)
	draw_arc(p, RADIUS, ARC_FROM, ARC_TO, 24, Color(UiStyle.color(&"panel"), 0.7 * alpha), ARC_WIDTH)
	if progress > 0.0:
		draw_arc(p, RADIUS, lerpf(ARC_TO, ARC_FROM, progress), ARC_TO, 24, Color(fill, alpha), ARC_WIDTH)

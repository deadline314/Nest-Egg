class_name HudInstruments
extends Control
## 角落儀表（NE-512、NE-592，design/22-living-scenes/UI_SYSTEM.md 的「HUD」）：
##   左上：生命——一顆心與心電圖，沒有數字；顏色、波高、快慢隨血量連續變（HealthPulse），快死時畫面最外圈泛一點紅。護盾沒滿才有一條細線。
##   右下：武器——畫面上最大的字是彈匣數字，右邊是備彈與武器代號；開槍跳一下，換彈時由下往上填滿，剩四分之一以下變紅。
## 只在需要時出現（HudRules：戰鬥中、數值改變後、低血量、換彈中常駐；閒置淡出），完整模式常駐。
## 自繪：數字只在改變或動畫時重畫；每格在動的心電圖是自己的一個節點（HealthPulse），不帶著其他東西一起重畫。

## 佔位的角落（occupied_rects 的鍵）：左上生命、右下武器。
const CORNERS: Array[String] = ["vitals", "weapon"]
const MARGIN := 20.0
const VITALS_ORIGIN := Vector2(MARGIN, 10.0)
## 右下：彈匣數字的字級、數字與右欄的間距、右欄（備彈、武器代號）的字級。
const WEAPON_RIGHT := 640.0 - MARGIN
const WEAPON_BOTTOM := 360.0 - 18.0
const AMMO_SIZE := 84.0
const COLUMN_GAP := 8.0
const RESERVE_SIZE := 24.0
const CODE_SIZE := 16.0
## 三位數的彈匣加上最長的代號會用到的範圍（地點標示等固定元素避開它）。
const WEAPON_AREA := Rect2(WEAPON_RIGHT - 212.0, WEAPON_BOTTOM - 66.0, 212.0, 66.0)
const LOW_RATIO := 0.25
## 開槍：數字跳起的時間與高度。
const KICK_TIME := 0.09
const KICK := 3.0

var presence := HudPresence.new()
## 有人在後面時的讓位（NE-670）；頭目血條那一塊由 HUD 填。
var yielding := HudYield.new()
## 手上能不能用槍（1 → 0 淡出）。
var _armed := 1.0
var health := -1
var max_health := 0
var guard_ratio := 1.0
var guard_broken := false
var mag := 0
var mag_size := 0
var reserve := 0
var weapon: WeaponData
var slot := -1
var reloading := false
var reload_progress := 0.0

var _pulse := HealthPulse.new()
var _edge := TextureRect.new()
var _fill := _AmmoFill.new()
## 沒滿血時，戰鬥外心電圖留著的透明度。
var _rest := 0.0
var _kick := INF
var _player_ref := PlayerRef.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material = UiStyle.scan_material()
	_edge.texture = HealthPulse.edge_texture()
	_edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_edge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.show_behind_parent = true
	_edge.visible = false
	add_child(_edge)
	_pulse.position = VITALS_ORIGIN
	for part: Control in [_pulse, _fill]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.use_parent_material = true
		add_child(part)
	add_to_group(UiKit.TEXT_GROUP)
	presence.linger = HudRules.timing("on_change_seconds")
	EventBus.player_health_changed.connect(_on_health_changed)
	EventBus.player_guard_changed.connect(_on_guard_changed)
	EventBus.player_loadout_changed.connect(_on_loadout_changed)
	Settings.display_changed.connect(queue_redraw)


## 測試與工具用：直接給數值（不經過事件）。
func show_values(current: int, maximum: int, loadout: Loadout) -> void:
	_on_health_changed(current, maximum)
	if loadout != null:
		_on_loadout_changed(loadout)


func is_low() -> bool:
	return max_health > 0 and (health == 1 or float(health) / float(max_health) <= LOW_RATIO)


func is_ammo_low() -> bool:
	return mag_size > 0 and float(mag) / float(mag_size) <= LOW_RATIO


func _on_health_changed(current: int, maximum: int) -> void:
	var first := health < 0
	var previous := health
	max_health = maxi(0, maximum)
	health = clampi(current, 0, max_health)
	if not first and health != previous:
		presence.poke()
	_pulse.set_health(health, max_health)
	queue_redraw()


func _on_guard_changed(current: float, maximum: float, broken: bool) -> void:
	var ratio := clampf(current / maxf(1.0, maximum), 0.0, 1.0)
	if ratio < guard_ratio - 0.001 or broken != guard_broken:
		presence.poke()
	guard_ratio = ratio
	guard_broken = broken
	queue_redraw()


func _on_loadout_changed(loadout: Loadout) -> void:
	if loadout == null:
		return
	var active := loadout.active_weapon()
	var same := active == weapon and loadout.active_slot == slot
	var left := loadout.mag_in(loadout.active_slot) if active != null else 0
	if not same or left != mag:
		presence.poke()
	if same and left < mag and not Settings.get_reduce_ui_motion():
		_kick = 0.0
	weapon = active
	slot = loadout.active_slot
	mag = left
	mag_size = active.magazine_size if active != null and active.has_magazine() else 0
	reserve = loadout.reserve_in(slot) if active != null else 0
	queue_redraw()


func _process(delta: float) -> void:
	var player := _player_ref.get_player(get_tree())
	var animating := false
	if is_instance_valid(player):
		var now := player.loadout.is_reloading()
		animating = now or now != reloading
		reloading = now
		reload_progress = player.loadout.reload_progress() if now else 0.0
		if animating:
			presence.poke()
	var hold := HudRules.hud_combat() or is_low() or reloading or (mag_size > 0 and mag == 0)
	var hidden := (health <= 0 and max_health > 0) or (is_instance_valid(player) and player.is_watching())  # 頭目登場時站著看，不能操作，也不擋住人
	var always := not HudRules.is_minimal() or not Settings.get_hud_auto_hide()
	animating = _update_yield(delta, player) or animating
	var before := presence.alpha
	presence.update(delta, hold, not always, hidden)
	animating = animating or presence.alpha != before
	# 用不到槍的時候彈藥整塊收起來；準星與身旁的彈匣看的也是主角的這個狀態。
	var armed := 0.0 if is_instance_valid(player) and player.is_noncombat_room() else 1.0
	animating = animating or _armed != armed
	_armed = move_toward(_armed, armed, delta * (presence.fade_out_speed if armed == 0.0 else presence.fade_in_speed))
	_rest = move_toward(_rest, HealthPulse.rest_alpha() if health < max_health and not hidden else 0.0, delta * (presence.fade_in_speed if hidden else presence.fade_out_speed))
	if _kick < KICK_TIME:
		animating = true
		_kick += delta
	_pulse.advance(delta, _vitals_alpha())
	_edge.modulate = Color(HealthPulse.edge_color(), 0.0 if hidden or max_health <= 0 else _pulse.edge_alpha())
	_edge.visible = _edge.modulate.a > 0.002
	# 靜止時不重畫：數值改變由設定值的地方各自 queue_redraw。
	if animating:
		queue_redraw()


## 主角或在打的敵人走到數字後面就變淡。回傳透明度有沒有變。
func _update_yield(delta: float, player: Player) -> bool:
	var before := yielding.vitals.alpha + yielding.weapon.alpha
	yielding.vitals.rect = _vitals_rect()
	yielding.vitals.warning = is_low()
	yielding.weapon.rect = _weapon_rect() if weapon != null else Rect2()
	yielding.weapon.warning = is_ammo_low()
	yielding.update(delta, player, get_viewport().get_canvas_transform())
	return yielding.vitals.alpha + yielding.weapon.alpha != before


func _draw() -> void:
	var alpha := _weapon_alpha()
	_fill.visible = false
	if max_health > 0 and _vitals_alpha() > 0.01:
		_draw_vitals(_vitals_alpha())
	if weapon != null and alpha > 0.01:
		_draw_weapon(alpha)


# ---------------------------------------------------------------------------
# 左上：生命
# ---------------------------------------------------------------------------

func _weapon_alpha() -> float:
	return presence.alpha * _armed * yielding.weapon.alpha


## 戰鬥外淡掉；沒滿血時不會完全消失。
func _vitals_alpha() -> float:
	return maxf(presence.alpha, _rest) * yielding.vitals.alpha


func _vitals_rect() -> Rect2:
	return Rect2(VITALS_ORIGIN, HealthPulse.EXTENT)


func _draw_vitals(alpha: float) -> void:
	var rect := _vitals_rect()
	UiStyle.shade(self, rect, alpha)
	# 護盾：沒滿才出現的細線；破防時整條變紅。
	if guard_ratio < 0.995 or guard_broken:
		var bar := Rect2(rect.position.x + HealthPulse.LINE_X, rect.end.y, rect.size.x - HealthPulse.LINE_X, 1.0)
		draw_rect(bar, Color(UiStyle.color(&"danger") if guard_broken else UiStyle.color(&"line"), alpha * 0.7))
		if not guard_broken:
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * guard_ratio, 2.0)), Color(UiStyle.color(&"ink"), alpha))


# ---------------------------------------------------------------------------
# 右下：武器與彈藥
# ---------------------------------------------------------------------------

func _code() -> String:
	return weapon.short_name_for(Story.language).to_upper()


func _reserve_text() -> String:
	return "" if mag_size <= 0 else "∞" if reserve < 0 else str(reserve)


## 換彈中寫的是換好之後會有幾發。
func _ammo_text() -> String:
	if not reloading:
		return str(mag)
	return str(mag_size if reserve < 0 else mini(mag_size, mag + reserve))


func _weapon_rect() -> Rect2:
	var column := maxf(PixelText.width(_code(), CODE_SIZE), PixelText.width(_reserve_text(), RESERVE_SIZE))
	var extent := Vector2(column, PixelText.cap_height(CODE_SIZE))
	if mag_size > 0:
		extent = Vector2(column + COLUMN_GAP + PixelText.width(_ammo_text(), AMMO_SIZE), PixelText.cap_height(AMMO_SIZE))
	return Rect2(Vector2(WEAPON_RIGHT, WEAPON_BOTTOM) - extent, extent)


func _draw_weapon(alpha: float) -> void:
	var rect := _weapon_rect()
	UiStyle.shade(self, rect, alpha)
	PixelText.draw(self, rect.end, _code(), CODE_SIZE, Color(UiStyle.color(&"accent"), alpha), true)
	if mag_size <= 0:
		return
	PixelText.draw(self, Vector2(rect.end.x, rect.position.y + PixelText.cap_height(RESERVE_SIZE)), _reserve_text(), RESERVE_SIZE, Color(UiStyle.color(&"muted"), alpha), true)
	var tint := Color(UiStyle.color(&"danger") if is_ammo_low() and not reloading else UiStyle.color(&"ink"), alpha)
	var at := Vector2(rect.position.x, rect.end.y)
	if _kick < KICK_TIME:
		at.y -= KICK * (1.0 - _kick / KICK_TIME)
	PixelText.draw(self, at, _ammo_text(), AMMO_SIZE, Color(tint, alpha * 0.25) if reloading else tint)
	if reloading:
		_fill.show_part(rect, _ammo_text(), reload_progress, tint)


## 畫面上佔的範圍（給世界提示避讓；畫面座標）。
func occupied_rects() -> Dictionary:
	var out := {}
	if max_health > 0 and _vitals_alpha() > 0.01:
		out["vitals"] = _vitals_rect()
	if weapon != null and _weapon_alpha() > 0.01:
		out["weapon"] = _weapon_rect()
	return out


## 換彈時由下往上長出來的亮字：和底下的暗字同一個位置，只露出下面 progress 的部分。
class _AmmoFill extends Control:
	var _text := ""
	var _tint := Color.WHITE

	func _init() -> void:
		clip_contents = true

	func show_part(rect: Rect2, text: String, progress: float, tint: Color) -> void:
		visible = true
		var height := rect.size.y * clampf(progress, 0.0, 1.0)
		position = Vector2(rect.position.x, rect.end.y - height)
		size = Vector2(rect.size.x, height + 2.0)
		_text = text
		_tint = tint
		queue_redraw()

	func _draw() -> void:
		PixelText.draw(self, Vector2(0.0, size.y - 2.0), _text, HudInstruments.AMMO_SIZE, _tint)

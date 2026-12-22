class_name HudInstruments
extends Control
## 角落儀表（NE-512，design/22-living-scenes/UI_SYSTEM.md 的「HUD」）：
##   左上：生命——實色的數字塊（反白字）＋分段格（斜切）＋護盾細條；低血量整組轉危險色並慢慢呼吸，失去的格子先白後消失。
##   右下：武器——大的彈匣數字、小的備彈、彈匣刻度、武器名稱與圖示、欄位編號（手上那一欄反白）；換彈時一條金色進度帶，空匣時危險色「EMPTY」與換彈鍵。
## 只在需要時出現（HudRules：戰鬥中、數值改變後、低血量、換彈中常駐；閒置淡出），完整模式常駐。
## 自繪、只在數值或動畫改變時重畫，不每格配置。

## 佔位的角落（occupied_rects 的鍵）：左上生命、右下武器。
const CORNERS: Array[String] = ["vitals", "weapon"]
const MARGIN := 12.0
## 左上的生命儀表。
const VITALS_ORIGIN := Vector2(MARGIN, MARGIN)
const NUMBER_HEIGHT := 20.0
const NUMBER_SIZE := 17
## 數字左右到底板邊的空隙；底板右緣往下內收，內收的量另外算。
const NUMBER_PAD := 2.0
const NUMBER_CUT := 6.0
## 數字基線到底板下緣。
const NUMBER_DROP := 4.0
const PIP := Vector2(9.0, 12.0)
const PIP_GAP := 2.0
const PIP_SKEW := 3.0
const MAX_PIPS := 12
## 右下的武器儀表（右緣、下緣）。
const WEAPON_RIGHT := 640.0 - MARGIN
const WEAPON_BOTTOM := 360.0 - MARGIN
const WEAPON_WIDTH := 150.0
const WEAPON_AREA := Rect2(WEAPON_RIGHT - WEAPON_WIDTH - 40.0, WEAPON_BOTTOM - 72.0, WEAPON_WIDTH + 40.0, 72.0)
const AMMO_SIZE := 30
const LOW_RATIO := 0.25
const LOST_TIME := 0.45
const ENTER := 0.12

var presence := HudPresence.new()
var health := -1
var max_health := 0
var guard_ratio := 1.0
var guard_broken := false
var mag := 0
var mag_size := 0
var reserve := 0
var weapon: WeaponData
var slot := -1
var slots: PackedByteArray = PackedByteArray()
var reloading := false
var reload_progress := 0.0

var _lost := PackedFloat32Array()
var _time := 0.0
var _player_ref := PlayerRef.new()
var _shown_since := -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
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


func _on_health_changed(current: int, maximum: int) -> void:
	var first := health < 0
	if maximum != max_health:
		max_health = maxi(0, maximum)
		_lost.resize(max_health)
		_lost.fill(-1.0)
	var previous := health
	health = clampi(current, 0, max_health)
	if not first and health < previous and not Settings.get_reduce_ui_motion():
		for i in range(health, mini(previous, max_health)):
			_lost[i] = 0.0
	if not first and health != previous:
		presence.poke()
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
	var changed := active != weapon or loadout.active_slot != slot or loadout.mag_in(loadout.active_slot) != mag
	weapon = active
	slot = loadout.active_slot
	mag = loadout.mag_in(slot) if active != null else 0
	mag_size = active.magazine_size if active != null and active.has_magazine() else 0
	reserve = loadout.reserve_in(slot) if active != null else 0
	slots.resize(Loadout.slot_limit())
	for i in slots.size():
		slots[i] = 1 if loadout.weapon_in(i) != null else 0
	if changed:
		presence.poke()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var player := _player_ref.get_player(get_tree())
	var reload_changed := false
	if is_instance_valid(player):
		var now := player.loadout.is_reloading()
		if now != reloading or now:
			reload_changed = true
			reloading = now
			reload_progress = player.loadout.reload_progress() if now else 0.0
			presence.poke()
	var low := max_health > 0 and float(health) / float(max_health) <= LOW_RATIO
	var hold := HudRules.hud_combat() or low or reloading or (mag_size > 0 and mag == 0)
	var hidden := (health <= 0 and max_health > 0) or (is_instance_valid(player) and player.is_watching())  # 頭目登場時站著看，不能操作，也不擋住人
	var always := not HudRules.is_minimal() or not Settings.get_hud_auto_hide()
	var before := presence.alpha
	presence.update(delta, hold, not always, hidden)
	if before <= 0.01 and presence.alpha > 0.01:
		_shown_since = _time
	var animating := presence.alpha != before or reload_changed or (low and presence.alpha > 0.01) \
			or (_shown_since >= 0.0 and _time - _shown_since <= UiStyle.duration("enter"))
	for i in _lost.size():
		if _lost[i] >= 0.0:
			animating = true
			_lost[i] += delta
			if _lost[i] > LOST_TIME:
				_lost[i] = -1.0
	# 靜止時不重畫：數值改變由設定值的地方各自 queue_redraw；這裡只處理淡入淡出、換彈、低血量呼吸與進場。
	if animating:
		queue_redraw()


## 進場掃描拉開的程度（0～1）。
func _open() -> float:
	return UiStyle.reveal(_time - _shown_since) if _shown_since >= 0.0 else 1.0


func _draw() -> void:
	var alpha := presence.alpha
	if alpha <= 0.01:
		return
	var open := _open()
	# 角落的暗色襯底：從角落往內淡出，亮的場景上字一樣讀得出來（不是方框）。
	_draw_corner_wash(Rect2(0, 0, 250, 70), true, alpha)
	_draw_corner_wash(Rect2(640 - 260, 360 - 96, 260, 96), false, alpha)
	if max_health > 0:
		_draw_vitals(alpha, open)
	if weapon != null:
		_draw_weapon(alpha, open)


func _draw_corner_wash(rect: Rect2, top_left: bool, alpha: float) -> void:
	# 角落最深、沿著兩條邊淡出：數字與格子所在的那條邊下面還留著一半的深度（亮天空下對比仍有 4.5 以上）。
	var dark := Color(UiStyle.color(&"panel"), 0.72 * alpha)
	var edge := Color(dark, dark.a * 0.5)
	var side := Color(dark, dark.a * 0.3)
	var clear := Color(dark, 0.0)
	var pts := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var colors := PackedColorArray([dark, edge, clear, side]) if top_left else PackedColorArray([clear, side, dark, edge])
	draw_polygon(pts, colors)


# ---------------------------------------------------------------------------
# 左上：生命
# ---------------------------------------------------------------------------

## 生命數字的底板大小：寬度跟著數字走，斜邊在基線的位置也留得出同樣的空隙。
static func number_block_size(number: String) -> Vector2:
	var number_w := UiStyle.heavy_font(true).get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE).x
	return Vector2(ceilf(number_w + NUMBER_PAD * 2.0 + slant_at_baseline()), NUMBER_HEIGHT)


## 底板右緣在數字基線的高度往內收了多少。
static func slant_at_baseline() -> float:
	return NUMBER_CUT * (NUMBER_HEIGHT - NUMBER_DROP) / NUMBER_HEIGHT


func _draw_vitals(alpha: float, open: float) -> void:
	var low := float(health) / float(max_health) <= LOW_RATIO
	var accent := UiStyle.color(&"danger") if low else UiStyle.color(&"accent")
	var breathe := 1.0 if Settings.get_reduce_ui_motion() or not low else 0.75 + 0.25 * sin(_time * 4.0)
	var origin := VITALS_ORIGIN + Vector2(UiStyle.glitch_offset(_time - _shown_since) if _shown_since >= 0.0 else 0.0, 0.0)
	var top := origin.y
	# 數字塊：實色斜切底＋反白的大數字。
	var number := "%02d" % health
	var block := Rect2(origin, number_block_size(number))
	var cut := NUMBER_CUT
	var block_pts := PackedVector2Array([block.position, Vector2(block.end.x, block.position.y), Vector2(block.end.x - cut, block.end.y), Vector2(block.position.x, block.end.y)])
	draw_colored_polygon(block_pts, Color(accent, alpha * breathe))
	var number_font := UiStyle.heavy_font(true)
	draw_string(number_font, Vector2(block.position.x + NUMBER_PAD, block.end.y - NUMBER_DROP), number, HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE, Color(UiStyle.color(&"panel"), alpha))
	# 分段格：每格一個斜的平行四邊形；有的格子實心、沒有的只留暗底。
	var count := mini(max_health, MAX_PIPS)
	var per := float(max_health) / float(count)
	var x := block.end.x + 4.0
	var shown := int(ceil(open * count))
	for i in count:
		if i >= shown:
			break
		var filled := float(i + 1) * per <= float(health) + 0.001
		var p := Vector2(x + i * (PIP.x + PIP_GAP), top + (NUMBER_HEIGHT - PIP.y) * 0.5)
		var shape := PackedVector2Array([p + Vector2(PIP_SKEW, 0), p + Vector2(PIP.x + PIP_SKEW, 0), p + Vector2(PIP.x, PIP.y), p + Vector2(0, PIP.y)])
		var lost: float = _lost[i] if i < _lost.size() else -1.0
		if filled:
			draw_colored_polygon(shape, Color(UiStyle.color(&"ink") if not low else accent, alpha * breathe))
		elif lost >= 0.0:
			draw_colored_polygon(shape, Color(Color.WHITE, alpha * (1.0 - lost / LOST_TIME)))
		else:
			draw_colored_polygon(shape, Color(UiStyle.color(&"panel"), alpha * 0.7))
			var outline := shape.duplicate()
			outline.append(shape[0])
			draw_polyline(outline, Color(UiStyle.color(&"line"), alpha), 1.0)
	# 護盾：分段格下面一條細的進度條，破防時轉危險色並空掉。
	var bar_x := block.end.x + 4.0 + PIP_SKEW
	var bar_w := count * (PIP.x + PIP_GAP) - PIP_GAP - PIP_SKEW
	var bar_y := top + NUMBER_HEIGHT + 3.0
	draw_rect(Rect2(bar_x, bar_y, bar_w, 2.0), Color(UiStyle.color(&"line"), alpha * 0.8))
	var guard_color := UiStyle.color(&"danger") if guard_broken else UiStyle.color(&"accent")
	draw_rect(Rect2(bar_x, bar_y, bar_w * (0.0 if guard_broken else guard_ratio) * open, 2.0), Color(guard_color, alpha))
	# 刻度：每四分之一一個小刻痕。
	for q in range(1, 4):
		var tx := bar_x + bar_w * q / 4.0
		draw_line(Vector2(tx, bar_y + 3.0), Vector2(tx, bar_y + 5.0), Color(UiStyle.color(&"muted"), alpha * 0.6), 1.0)


# ---------------------------------------------------------------------------
# 右下：武器與彈藥
# ---------------------------------------------------------------------------

func _draw_weapon(alpha: float, open: float) -> void:
	var right := WEAPON_RIGHT + (UiStyle.glitch_offset(_time - _shown_since) if _shown_since >= 0.0 else 0.0)
	var bottom := WEAPON_BOTTOM
	var ink := UiStyle.color(&"ink")
	var muted := UiStyle.color(&"muted")
	var low := mag_size > 0 and float(mag) / float(mag_size) <= LOW_RATIO
	var empty := mag_size > 0 and mag == 0
	var number_font := UiStyle.heavy_font(true)
	var label_font := Typography.font(&"label")
	var label_size := UiKit.role_size(&"label")
	# 備彈（小字）貼右緣，彈匣數字（大字）在它左邊。
	# 備彈前面一條斜線（「彈匣／備彈」的讀法），不另外加外文小標。
	var reserve_text := "/∞" if reserve < 0 else "/%03d" % reserve
	var reserve_w := UiKit.special_font(&"readout").get_string_size(reserve_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var number_text := ("%02d" % mag) if mag_size > 0 else "--"
	var number_w := number_font.get_string_size(number_text, HORIZONTAL_ALIGNMENT_LEFT, -1, AMMO_SIZE).x
	var baseline := bottom - 8.0
	var number_color := UiStyle.color(&"danger") if low else ink
	draw_string(number_font, Vector2(right - reserve_w - 6.0 - number_w, baseline), number_text, HORIZONTAL_ALIGNMENT_LEFT, -1, AMMO_SIZE, Color(number_color, alpha))
	draw_string(UiKit.special_font(&"readout"), Vector2(right - reserve_w, baseline), reserve_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(muted, alpha))
	# 彈匣刻度：數字下方一排細刻度，剩下的亮、用掉的暗。
	if mag_size > 0:
		var ticks := mini(mag_size, 30)
		var tick_w := (WEAPON_WIDTH - 10.0) / ticks
		var filled := int(round(float(mag) / float(mag_size) * ticks))
		for i in int(ceil(open * ticks)):
			var tx := right - (ticks - i) * tick_w
			var on := i < filled
			draw_rect(Rect2(tx, bottom - 4.0, maxf(1.0, tick_w - 1.0), 3.0 if on else 1.0), Color((UiStyle.color(&"danger") if low else UiStyle.color(&"accent")) if on else UiStyle.color(&"line"), alpha))
	# 武器名稱列：實色名牌（反白字）＋圖示，在數字上方。
	var name := weapon.short_name if not weapon.short_name.is_empty() else weapon.display_name_for(Story.language)
	var plate_font := UiStyle.heavy_font(true)
	var plate_w := plate_font.get_string_size(name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 14.0
	var plate := Rect2(right - plate_w, baseline - AMMO_SIZE - 16.0, plate_w, 13.0)
	var plate_pts := PackedVector2Array([plate.position + Vector2(5, 0), Vector2(plate.end.x, plate.position.y), plate.end, Vector2(plate.position.x, plate.end.y)])
	draw_colored_polygon(plate_pts, Color(UiStyle.color(&"objective"), alpha))
	draw_string(plate_font, Vector2(plate.position.x + 8.0, plate.end.y - 2.5), name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(UiStyle.color(&"panel"), alpha))
	var icon := WeaponIcons.texture(weapon)
	if icon != null:
		var fitted := WeaponIcons.fit(icon)
		var icon_rect := Rect2(Vector2(plate.position.x - fitted.size.x - 6.0, plate.position.y - 2.0) + Vector2(0, (plate.size.y - fitted.size.y) * 0.5), fitted.size)
		draw_texture_rect(icon, icon_rect, false, Color(ink, alpha))
	# 欄位編號：手上那一欄反白。
	var sx := right
	for i in range(slots.size() - 1, -1, -1):
		if slots[i] == 0:
			continue
		var text := "%02d" % (i + 1)
		var w := label_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x + 6.0
		sx -= w
		var cell := Rect2(sx, plate.position.y - 13.0, w, 10.0)
		if i == slot:
			draw_rect(cell, Color(UiStyle.color(&"accent"), alpha))
		draw_string(label_font, Vector2(cell.position.x + 3.0, cell.end.y - 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color(UiStyle.color(&"panel") if i == slot else muted, alpha))
		sx -= 2.0
	# 狀態帶：換彈中（金色進度）、空匣（危險色＋換彈鍵）。
	if reloading or empty:
		var band := Rect2(right - WEAPON_WIDTH, baseline - AMMO_SIZE - 16.0, WEAPON_WIDTH - plate_w - (0.0 if icon == null else 34.0), 13.0)
		if band.size.x > 30.0:
			var color := UiStyle.color(&"objective") if reloading else UiStyle.color(&"danger")
			draw_rect(Rect2(band.position, Vector2(band.size.x * (reload_progress if reloading else 1.0), band.size.y)), Color(color, alpha * 0.85))
			draw_rect(band, Color(color, alpha), false, 1.0)
			# 換彈中只有進度帶（數字已經寫著剩幾發）；空匣才寫要按哪個鍵。
			if empty and not reloading:
				draw_string(label_font, Vector2(band.position.x + 4.0, band.end.y - 3.0), AmmoRing.reload_hint_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color(ink, alpha))


## 畫面上佔的範圍（給世界提示避讓；畫面座標）。
func occupied_rects() -> Dictionary:
	var out := {}
	if presence.alpha <= 0.01:
		return out
	if max_health > 0:
		out["vitals"] = Rect2(VITALS_ORIGIN, Vector2(number_block_size("%02d" % health).x + 4.0 + mini(max_health, MAX_PIPS) * (PIP.x + PIP_GAP), 30.0))
	if weapon != null:
		out["weapon"] = WEAPON_AREA
	return out

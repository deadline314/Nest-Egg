class_name HudInstruments
extends Control
## 角落儀表（NE-512、NE-592，design/22-living-scenes/UI_SYSTEM.md 的「HUD」）：
##   左上：生命——大數字＋心電圖，一下心跳一格血，掃描點往右走；剩一格時變慢、變平、變紅，畫面邊緣泛紅；受傷那一刻抖一下。護盾沒滿才有一條細線。
##   右下：武器——畫面上最大的字是彈匣數字，右邊是備彈與武器代號；開槍跳一下，換彈時由下往上填滿，剩四分之一以下變紅。
## 只在需要時出現（HudRules：戰鬥中、數值改變後、低血量、換彈中常駐；閒置淡出），完整模式常駐。
## 自繪：數字只在改變或動畫時重畫；每格在動的心電圖是自己的一個節點（_Pulse），不帶著其他東西一起重畫。

## 佔位的角落（occupied_rects 的鍵）：左上生命、右下武器。
const CORNERS: Array[String] = ["vitals", "weapon"]
const MARGIN := 20.0
## 左上：數字的左上角、字級，與心電圖的大小。
const VITALS_ORIGIN := Vector2(MARGIN, 14.0)
const HEALTH_SIZE := 36.0
const PULSE_SIZE := Vector2(126.0, 26.0)
const PULSE_GAP := 9.0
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
## 受傷：失去的那幾下心跳收平的時間、整組抖動的時間與幅度。開槍：數字跳起的時間與高度。
const LOST_TIME := 0.4
const SHAKE_TIME := 0.2
const SHAKE := 2.5
const KICK_TIME := 0.09
const KICK := 3.0
## 快死時畫面邊緣泛紅的寬度與深度（不閃）。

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
var reloading := false
var reload_progress := 0.0

var _pulse := _Pulse.new()
var _fill := _AmmoFill.new()
var _hurt := INF
var _kick := INF
var _player_ref := PlayerRef.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	material = UiStyle.scan_material()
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
		if health < previous and not Settings.get_reduce_ui_motion():
			_hurt = 0.0
	_pulse.set_beats(health, max_health, is_low(), previous if _hurt == 0.0 else health)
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
	var before := presence.alpha
	presence.update(delta, hold, not always, hidden)
	animating = animating or presence.alpha != before
	if _hurt < LOST_TIME:
		animating = true
		_hurt += delta
	if _kick < KICK_TIME:
		animating = true
		_kick += delta
	_pulse.advance(delta, presence.alpha, clampf(1.0 - _hurt / LOST_TIME, 0.0, 1.0))
	# 靜止時不重畫：數值改變由設定值的地方各自 queue_redraw。
	if animating:
		queue_redraw()


func _draw() -> void:
	var alpha := presence.alpha
	_fill.visible = false
	if alpha <= 0.01:
		return
	if max_health > 0:
		_draw_vitals(alpha)
	if weapon != null:
		_draw_weapon(alpha)


# ---------------------------------------------------------------------------
# 左上：生命
# ---------------------------------------------------------------------------

func _vitals_rect() -> Rect2:
	return Rect2(VITALS_ORIGIN, Vector2(PixelText.width(str(health), HEALTH_SIZE) + PULSE_GAP + PULSE_SIZE.x, PULSE_SIZE.y + 4.0))


func _draw_vitals(alpha: float) -> void:
	var tint := UiStyle.color(&"danger") if is_low() else UiStyle.color(&"accent")
	var rect := _vitals_rect()
	UiStyle.shade(self, rect, alpha)
	if _hurt < SHAKE_TIME:
		rect.position.x += sin(_hurt * 95.0) * SHAKE * (1.0 - _hurt / SHAKE_TIME)
	var baseline := rect.position.y + (PULSE_SIZE.y + PixelText.cap_height(HEALTH_SIZE)) * 0.5
	PixelText.draw(self, Vector2(rect.position.x, baseline), str(health), HEALTH_SIZE, Color(tint, alpha))
	_pulse.position = Vector2(rect.end.x - PULSE_SIZE.x, rect.position.y)
	# 護盾：沒滿才出現的細線；破防時整條變紅。
	if guard_ratio < 0.995 or guard_broken:
		var bar := Rect2(rect.end.x - PULSE_SIZE.x, rect.position.y + PULSE_SIZE.y + 3.0, PULSE_SIZE.x, 1.0)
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
	if presence.alpha <= 0.01:
		return out
	if max_health > 0:
		out["vitals"] = _vitals_rect()
	if weapon != null:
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


## 心電圖：整條折線在血量改變時算一次；掃描點每走 STEP 像素重畫一次，走過的地方亮、快被掃到的地方暗。
class _Pulse extends Control:
	const STEP := 2.0
	## 掃完一趟的秒數：平常、快死。
	const SWEEP := 1.7
	const SWEEP_LOW := 3.4
	## 一下心跳的形狀：橫向是一格寬的比例，縱向是高度的比例（往上為正）。
	const BEAT: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.3, 0.0), Vector2(0.35, 0.16), Vector2(0.4, 0.0), Vector2(0.44, -0.16),
		Vector2(0.5, 1.0), Vector2(0.56, -0.5), Vector2(0.6, 0.0), Vector2(0.7, 0.24), Vector2(0.78, 0.0)]
	const BASELINE := 0.66
	## 快死時心跳只剩這麼高。
	const FAINT := 0.45

	var _points := PackedVector2Array()
	var _colors := PackedColorArray()
	var _beats := 0
	var _total := 0
	var _from := 0
	var _low := false
	var _lost := 0.0
	var _head := 0.0
	var _drawn_head := -1.0
	var _alpha := 0.0

	func set_beats(beats: int, total: int, low: bool, from: int) -> void:
		_beats = beats
		_total = total
		_low = low
		_from = maxi(beats, from)
		_lost = 1.0 if _from > beats else 0.0
		_rebuild()

	func advance(delta: float, alpha: float, lost: float) -> void:
		var changed := alpha != _alpha
		_alpha = alpha
		visible = alpha > 0.01 and _total > 0
		if not visible:
			return
		if lost != _lost and _from > _beats:
			_lost = lost
			_rebuild()
		if not Settings.get_reduce_ui_motion():
			_head = fposmod(_head + delta / (SWEEP_LOW if _low else SWEEP) * HudInstruments.PULSE_SIZE.x, HudInstruments.PULSE_SIZE.x)
			changed = changed or absf(_head - _drawn_head) >= STEP
		if changed:
			queue_redraw()

	func _rebuild() -> void:
		_points.clear()
		var step := HudInstruments.PULSE_SIZE.x / maxf(1.0, _total)
		var base := HudInstruments.PULSE_SIZE.y * BASELINE
		for i in _total:
			var strength := (FAINT if _low else 1.0) if i < _beats else _lost if i < _from else 0.0
			for point in BEAT:
				_points.append(Vector2((i + point.x) * step, base * (1.0 - point.y * strength)))
		_points.append(Vector2(HudInstruments.PULSE_SIZE.x, base))
		_colors.resize(_points.size())
		queue_redraw()

	func _draw() -> void:
		if _points.size() < 2:
			return
		var still := Settings.get_reduce_ui_motion()
		var tint := UiStyle.color(&"danger") if _low else UiStyle.color(&"accent")
		_drawn_head = _head
		for i in _points.size():
			# 剛掃過的最亮，離掃描點越久越暗。
			var age := 0.0 if still else fposmod(_head - _points[i].x, HudInstruments.PULSE_SIZE.x) / HudInstruments.PULSE_SIZE.x
			_colors[i] = Color(tint, _alpha * lerpf(1.0, 0.3, age))
		draw_polyline_colors(_points, _colors, 1.4)
		if still:
			return
		draw_rect(Rect2(Vector2(_head, _height_at(_head)) - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), Color(UiStyle.color(&"ink"), _alpha))

	func _height_at(x: float) -> float:
		for i in range(1, _points.size()):
			if _points[i].x >= x:
				var from := _points[i - 1]
				return lerpf(from.y, _points[i].y, inverse_lerp(from.x, _points[i].x, x) if _points[i].x > from.x else 1.0)
		return _points[-1].y

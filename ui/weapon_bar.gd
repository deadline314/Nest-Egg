class_name WeaponBar
extends VBoxContainer
## HUD 的武器欄：每個有武器的欄一列（欄號、槍的圖示、名稱），手上武器高亮。不顯示子彈數量：
## 子彈常駐在主角身旁（見 AmmoTray）。沒有武器的欄不顯示（不排一整列空格，NE-433），列由下往上排、最後一列固定在底邊；
## 拿到新武器時那一列出現並亮起。滑鼠移到那一列顯示武器說明。
## 換武器時選取框滑到新的那一列、新武器的名稱短暫提亮（NE-389）；「減少動態」時直接到位。
## 彈匣狀態（滿、低量、空）仍記在每一列的 state（供測試與其他介面查詢），近戰武器與沒有槍外觀的武器用彈種圖示。

const ROW_SIZE := Vector2(132, 18)
const LOW_RATIO := 0.25
const EMPTY_SLOT_HELP := {
	"zh": "空欄位，按 {weapon_prev} 或 {weapon_next} 切換已裝備的武器。",
	"ja": "空き枠です。装備した武器は {weapon_prev}／{weapon_next} で切り替えます。",
	"en": "Empty slot. Use {weapon_prev} or {weapon_next} to switch equipped weapons.",
}

## 主角和武器欄真的重疊時（例如站在畫面左下角的低處），武器欄讓位變淡，不蓋住腳邊（NE-264）。
const MAKE_WAY_ALPHA := 0.3
const MAKE_WAY_SPEED := 5.0
## 主角在畫面上佔的範圍（相對腳底的世界座標）。
const PLAYER_BOX := Rect2(-12, -60, 24, 62)
## 選取框滑到新一列的時間，與新武器名稱提亮後退回原色的時間。
const SELECT_TIME := 0.1
const NAME_FLASH_TIME := 0.25
const ROW_GAP := 2
## 拿到新武器（NE-433）：那一列的外框與名稱亮起再退回，旁邊一句操作提示停留幾秒後淡出。
const ANNOUNCE_TIME := 0.6
const HINT_TIME := 4.0
const HINT_FADE := 0.5
const HINT_GAP := 6.0
## 提示先選位置、再出現：拿到新槍後的這一小段時間裡找一個沒有世界提示（機關說明等）蓋著的位置，
## 時間到才在那裡淡入，之後位置不再改（不會跳來跳去）。都被蓋住時用第一個位置。
const HINT_LEAD := 0.3
const HINT_FADE_IN := 0.15

var _rows: Array[_Row] = []
var _player_ref := PlayerRef.new()
## 手上武器所在的欄（-1＝沒有）、選取框目前的 y 與名稱提亮的程度（0～1）。
var _active_slot := -1
var _select_y := 0.0
var _select_target := 0.0
var _name_flash := 0.0
var _select_tween: Tween
static var _select_box: ChamferBox
var _announce_slot := -1
## 新武器那一列亮起的程度（1 → 0）與提示剩下的秒數。
var _announce := 0.0
var _hint_text := ""
var _hint_left := 0.0
var _hint_lead := 0.0
## 提示框在武器欄本地座標的位置（畫的時候記下來）；世界裡的提示文字會避開它。
var _hint_rect := Rect2()


## 排 rows 列時整條武器欄的高度。
static func height_for(rows: int) -> float:
	return rows * ROW_SIZE.y + maxi(0, rows - 1) * ROW_GAP


func _ready() -> void:
	add_theme_constant_override(&"separation", ROW_GAP)
	mouse_filter = Control.MOUSE_FILTER_PASS
	# 高度固定為全部格數，列靠下排：有幾把武器就從底邊往上長。
	alignment = BoxContainer.ALIGNMENT_END
	custom_minimum_size = Vector2(ROW_SIZE.x, height_for(Loadout.slot_limit()))
	for slot in Loadout.slot_limit():
		var row := _Row.new()
		row.slot = slot
		row.visible = false
		add_child(row)
		_rows.append(row)


## 換槍提示框的位置：先選新武器那一列的右邊，被世界提示蓋住就改到武器欄上方；出現之後固定不動。
func _layout_hint() -> void:
	var top := row_y(_announce_slot)
	if _hint_left <= 0.0 or _hint_text.is_empty() or top < 0.0:
		_hint_rect = Rect2()
		return
	if _hint_lead <= 0.0 and _hint_rect.has_area():
		return
	var width := UiKit.font().get_string_size(_hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY).x + 12.0
	var first_row := INF
	for row in _rows:
		if row.visible:
			first_row = minf(first_row, row_y(row.slot))
	var spots: Array[Rect2] = [Rect2(size.x + HINT_GAP, top, width, ROW_SIZE.y),
			Rect2(0.0, first_row - ROW_SIZE.y - HINT_GAP, width, ROW_SIZE.y)]
	_hint_rect = pick_hint_spot(spots, func(spot: Rect2) -> bool: return PromptLayout.covers(_to_world(spot)))


## 第一個沒被蓋住的位置；都被蓋住時用第一個。
static func pick_hint_spot(spots: Array[Rect2], covered: Callable) -> Rect2:
	for spot in spots:
		if not bool(covered.call(spot)):
			return spot
	return spots[0] if not spots.is_empty() else Rect2()


func _to_world(local: Rect2) -> Rect2:
	if not is_inside_tree():
		return Rect2()
	return get_viewport().get_canvas_transform().affine_inverse() * (get_global_transform_with_canvas() * local)


## 換槍提示框在世界座標的範圍（沒有顯示時是空的矩形）。
func hint_world_rect() -> Rect2:
	if _hint_left <= 0.0 or not _hint_rect.has_area():
		return Rect2()
	return _to_world(_hint_rect)


## slot 那一列的本地 y（依目前顯示的列計算，不必等排版）。不顯示的列回傳 -1。
func row_y(slot: int) -> float:
	var shown := 0
	var index := -1
	for row in _rows:
		if row.visible:
			if row.slot == slot:
				index = shown
			shown += 1
	if index < 0:
		return -1.0
	return height_for(_rows.size()) - height_for(shown - index)


## 目前顯示幾列（測試用）。
func shown_rows() -> int:
	return _rows.filter(func(row: _Row) -> bool: return row.visible).size()


func _process(delta: float) -> void:
	if _announce > 0.0 or _hint_left > 0.0:
		_announce = maxf(0.0, _announce - delta / ANNOUNCE_TIME)
		_hint_left = maxf(0.0, _hint_left - delta)
		_hint_lead = maxf(0.0, _hint_lead - delta)
		_layout_hint()
		queue_redraw()
		if _announce_slot >= 0 and _announce_slot < _rows.size():
			_rows[_announce_slot].queue_redraw()
	var target := 1.0
	var player := _player_ref.get_player(get_tree())
	if player != null and is_visible_in_tree():
		var to_screen := get_viewport().get_canvas_transform()
		var feet := to_screen * (player.global_position + PLAYER_BOX.position)
		var box := Rect2(feet, PLAYER_BOX.size * to_screen.get_scale())
		if box.intersects(get_global_rect()):
			target = MAKE_WAY_ALPHA
	modulate.a = move_toward(modulate.a, target, delta * MAKE_WAY_SPEED)


## 拿到一把新武器：slot 那一列亮起，hint（可用 {動作} 佔位符）在那一列旁邊停留幾秒。不停住遊戲、不蓋畫面中央。
func announce(slot: int, hint := "") -> void:
	if slot < 0 or slot >= _rows.size():
		return
	_announce_slot = slot
	_announce = 1.0
	_hint_text = InputBindings.format(hint) if not hint.is_empty() else ""
	_hint_left = HINT_LEAD + HINT_TIME if not _hint_text.is_empty() else 0.0
	_hint_lead = HINT_LEAD if not _hint_text.is_empty() else 0.0
	_hint_rect = Rect2()
	_layout_hint()
	queue_redraw()
	_rows[slot].queue_redraw()


## 新武器的亮起與提示是否還在（測試與截圖用）。
func is_announcing() -> bool:
	return _announce > 0.0 or _hint_left > 0.0


func hint_text() -> String:
	return _hint_text if _hint_left > 0.0 else ""


## 提示已經畫出來了（佔位的那一小段時間還沒有）。
func is_hint_visible() -> bool:
	return _hint_left > 0.0 and _hint_lead <= 0.0 and _hint_rect.has_area()


## 目前是否在讓位（測試與截圖用）。
func is_making_way() -> bool:
	return modulate.a < 0.99


## 依目前的武器配置更新所有列。
func update_from(loadout: Loadout) -> void:
	for row in _rows:
		var weapon := loadout.weapon_in(row.slot)
		row.weapon = weapon
		row.visible = weapon != null
		row.active = weapon != null and row.slot == loadout.active_slot
		if weapon == null:
			row.state = AmmoIcons.State.EMPTY
		else:
			if weapon.has_magazine():
				row.state = _state_for(loadout.mag_in(row.slot), weapon.magazine_size)
			else:
				row.state = AmmoIcons.State.FULL
		row.queue_redraw()
	var slot := loadout.active_slot if loadout.weapon_in(loadout.active_slot) != null else -1
	if slot != _active_slot:
		_move_selection(slot)
	elif slot >= 0 and not is_equal_approx(row_y(slot), _select_target):
		# 新的一列出現，上面的列往上移：選取框跟著那一列走，不滑動。
		_select_target = row_y(slot)
		_set_select_y(_select_target)


## 選取框移到 slot 那一列：第一次出現、沒有武器或「減少動態」時直接到位，其餘情況滑過去。
## 連續快速切換時停掉上一次的動畫，從目前的位置滑向最後一次的目標。
func _move_selection(slot: int) -> void:
	var appearing := _active_slot < 0
	_active_slot = slot
	if _select_tween != null and _select_tween.is_valid():
		_select_tween.kill()
	_name_flash = 0.0
	_select_target = maxf(row_y(slot), 0.0)
	var target := _select_target
	if slot < 0 or appearing or not is_inside_tree() or Settings.get_reduce_ui_motion():
		_set_select_y(target)
		return
	_select_tween = create_tween().set_parallel(true)
	_select_tween.tween_method(_set_select_y, _select_y, target, SELECT_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_select_tween.tween_method(_set_name_flash, 1.0, 0.0, NAME_FLASH_TIME)


func _set_select_y(value: float) -> void:
	_select_y = value
	queue_redraw()


func _set_name_flash(value: float) -> void:
	_name_flash = value
	if _active_slot >= 0 and _active_slot < _rows.size():
		_rows[_active_slot].queue_redraw()


## 選取框目前的位置（本地 y）與是否還在移動（測試用）。
func selection_y() -> float:
	return _select_y


func is_selection_moving() -> bool:
	return not is_equal_approx(_select_y, _select_target)


func _draw() -> void:
	if _active_slot >= 0:
		if _select_box == null:
			_select_box = ChamferBox.make(Color(Palette.UI_PANEL_HI, 0.85), Palette.CYAN_DIM, 3)
		var rect := Rect2(0.0, _select_y, size.x, ROW_SIZE.y)
		_select_box.draw(get_canvas_item(), rect)
		draw_rect(Rect2(0.0, _select_y + 3.0, 2.0, ROW_SIZE.y - 6.0), Palette.CYAN)
	_draw_announce()


func _draw_announce() -> void:
	if _announce_slot < 0 or _announce_slot >= _rows.size():
		return
	var top := row_y(_announce_slot)
	if top < 0.0:
		return
	if _announce > 0.0:
		# 「減少動態」時不漸變：整段維持亮起，時間到才收掉。
		var glow := 1.0 if Settings.get_reduce_ui_motion() else _announce
		draw_rect(Rect2(0.0, top, size.x, ROW_SIZE.y), Color(Palette.CYAN.lightened(0.4), 0.9 * glow), false, 1.0)
	if _hint_text.is_empty() or _hint_left <= 0.0:
		return
	if _hint_lead > 0.0:
		return  # 先佔位：世界提示正在讓開，提示還不畫
	var shown := HINT_TIME - _hint_left  # 畫出來之後經過的秒數
	var alpha := 1.0
	if not Settings.get_reduce_ui_motion():
		alpha = minf(clampf(_hint_left / HINT_FADE, 0.0, 1.0), clampf(shown / HINT_FADE_IN, 0.0, 1.0))
	var font := UiKit.font()
	var box := _hint_rect
	if not box.has_area():
		return
	# 底與外框跟著文字一起淡出（不用共用樣式盒，才能逐格調透明度）。
	draw_rect(box, Color(Palette.UI_PANEL, 0.85 * alpha))
	draw_rect(box, Color(Palette.CYAN_DIM, alpha), false, 1.0)
	draw_rect(Rect2(box.position.x, box.position.y + 3.0, 2.0, ROW_SIZE.y - 6.0), Color(Palette.CYAN, alpha))
	draw_string(font, box.position + Vector2(6.0, 13.0), _hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY, Color(Palette.UI_TEXT, alpha))


func row_count() -> int:
	return _rows.size()


func row_state(slot: int) -> AmmoIcons.State:
	return _rows[slot].state if slot >= 0 and slot < _rows.size() else AmmoIcons.State.EMPTY


static func _state_for(mag: int, capacity: int) -> AmmoIcons.State:
	if mag <= 0:
		return AmmoIcons.State.EMPTY
	if float(mag) / float(maxi(1, capacity)) <= LOW_RATIO:
		return AmmoIcons.State.LOW
	return AmmoIcons.State.FULL


class _Row:
	extends Control

	var slot := 0
	var weapon: WeaponData
	var active := false
	var state: AmmoIcons.State = AmmoIcons.State.EMPTY

	func _init() -> void:
		custom_minimum_size = WeaponBar.ROW_SIZE
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _get_tooltip(_at_position: Vector2) -> String:
		if weapon != null:
			return weapon.description_for(Story.language)
		return InputBindings.format(WeaponBar.EMPTY_SLOT_HELP.get(Story.language, WeaponBar.EMPTY_SLOT_HELP[StoryLocale.SOURCE_LANGUAGE]))

	func _draw() -> void:
		var font := UiKit.font()
		var muted := Color(Palette.UI_MUTED, 0.5)
		# 選取框由武器欄本身畫（會在列與列之間滑動），這裡只畫內容。
		draw_string(font, Vector2(7, 13), str(slot + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY, Palette.CYAN if active else muted)
		if weapon == null:
			draw_string(font, Vector2(24, 13), "—", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY, muted)
			return
		var tint := Color.WHITE if active else Color(1, 1, 1, 0.6)
		var gun := WeaponIcons.texture(weapon)
		if gun != null:
			var fitted := WeaponIcons.fit(gun)
			draw_texture_rect(gun, Rect2(Vector2(20, 2) + fitted.position, fitted.size), false, tint)
		else:
			draw_texture_rect(AmmoIcons.for_weapon(weapon, state), Rect2(Vector2(28, 2), AmmoIcons.CELL), false, tint)
		var color := weapon.color if active else Palette.UI_MUTED
		if active:
			var bar := get_parent() as WeaponBar
			if bar != null and bar._name_flash > 0.0:
				color = color.lerp(Palette.WHITE, bar._name_flash)
		var owner_bar := get_parent() as WeaponBar
		if owner_bar != null and owner_bar._announce_slot == slot and owner_bar._announce > 0.0:
			color = color.lerp(Palette.WHITE, owner_bar._announce)
		draw_string(font, Vector2(54, 13), weapon.short_name_for(Story.language),
				HORIZONTAL_ALIGNMENT_LEFT, 70, UiKit.FS_BODY, color)

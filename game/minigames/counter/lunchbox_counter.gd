class_name LunchboxCounter
extends CounterScreen
## 第三章在診所的掛號櫃台上開老賈的便當盒（NE-614）：蓋子鏽住了，用指節沿著邊敲。
## 鏽住的地方聲音悶、鏽屑掉下來；鬆了的地方聲音亮、蓋子跟著跳一下。整圈都鬆了就彈開，翻過來看裡面寫的名字。
## 沒有失敗，敲哪裡都可以。文字與哪裡鏽得多厚在 data/owned_things/ch3_lunchbox.json。

const OPEN := &"ch3_t_lunchbox_open"
const WHOSE := &"ch3_t_lunchbox_zhi"
const CHOICE := &"ch3_t_lunchbox_choice"
const CHOICES: Dictionary[StringName, StringName] = {&"ch3_t_lunchbox_return": &"return", &"ch3_t_lunchbox_keep": &"keep"}

const BOX_AT := Vector2(322, 214)
## 盒子的圖在畫面上多寬；三張圖同一個大小，疊起來剛好。
const BOX_WIDE := 290.0
## 蓋子邊緣離中心多遠；八個點從左上角順時針。
const RIM := Vector2(128, 88)
const SPOTS: Array[Vector2] = [Vector2(-0.93, -0.92), Vector2(0, -1), Vector2(0.93, -0.92), Vector2(1, 0), Vector2(0.93, 0.92), Vector2(0, 1), Vector2(-0.93, 0.92), Vector2(-1, 0)]
const NEAR := 46.0
const KNOCK_GAP := 0.16
const DIP := 7.0
const LID_BIG := 1.1
const LID_AT := Vector2(322, 222)
## 橡皮筋綁著的時候拉得又細又長，拿下來就縮回去、變寬。
const BAND_TAUT := Vector2(0.55, 1.2)
const PENCIL := Color(0.2, 0.2, 0.23, 0.82)
## 紙在蓋子內側的範圍（以圖的中心為原點、BOX_WIDE 為寬）。
const PAPER := Rect2(-106, -70, 212, 136)
const LINE_STEP := 21.0
## 蓋子上那塊膠布的範圍（同樣以 BOX_WIDE 為寬）。
const TAPE := Rect2(-36, -51, 63, 38)

## 每個點還要敲幾下才鬆。
var stuck := PackedInt32Array()
var _base: Sprite2D
var _lid: Sprite2D
var _inside: Sprite2D
var _band: Sprite2D
var _rust: Array[Sprite2D] = []
var _flakes: _Flakes
var _jump := PackedFloat32Array()
var _rest := 0.0
var _dip := 0.0
var _idle := 0.0

signal _loosened


static func scene_ids() -> PackedStringArray:
	return PackedStringArray([OPEN, WHOSE, CHOICE] + CHOICES.keys())


func _build_counter() -> void:
	stuck = PackedInt32Array(_spec["rust"])
	_jump.resize(SPOTS.size())
	_jump.fill(0.0)
	var top := _art(ART + "reception_top.webp")
	if top != null:
		_sheet_of(top, Rect2(Vector2.ZERO, top.get_size()), Rect2(0.0, COUNTER_TOP, VIEW.x, VIEW.y - COUNTER_TOP + 4.0))
		# 說話時桌面往上抬，下面露出來的是櫃台的正面。
		_sheet_of(top, Rect2(0.0, top.get_height() - 12.0, top.get_width(), 6.0), Rect2(0.0, VIEW.y + 3.0, VIEW.x, TALK_RAISE + 20.0))
	_shadow()
	_base = _layer("box_base")
	_lid = _layer("box_lid")
	_add_rust()
	_band = _layer("box_band")
	if _band.texture != null:
		_band.scale = BAND_TAUT * (RIM.y * 2.0) / _band.texture.get_height()
	_band.position += Vector2(58, 0)
	_flakes = _Flakes.new()
	_strip.add_child(_flakes)
	_inside = _layer("box_lid_inside")
	_inside.hide()
	var names := PackedStringArray()
	for line: Dictionary in _spec["names"]:
		names.append(RecorderLoop.local(line))
	_write_on(_inside, names, PAPER, 15)
	_write_on(_lid, PackedStringArray([RecorderLoop.local(_spec["label"])]), TAPE, 16)


func _sheet_of(art: Texture2D, from: Rect2, to: Rect2) -> void:
	var part := Sprite2D.new()
	part.texture = art
	part.region_enabled = true
	part.region_rect = from
	part.centered = false
	part.scale = to.size / from.size
	part.position = to.position
	part.modulate = DIM
	_strip.add_child(part)


func _layer(art: String) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = _art(ART + art + ".png")
	if sprite.texture != null:
		sprite.scale = Vector2.ONE * BOX_WIDE / sprite.texture.get_width()
	sprite.position = BOX_AT
	sprite.modulate = DIM
	_strip.add_child(sprite)
	return sprite


## 每個點自己的那一塊鏽：敲一下淡一點，鬆了就沒了。蓋子切成九格，中間那格沒有鏽。
func _add_rust() -> void:
	var art := _art(ART + "box_lid_rust.png")
	if art == null:
		return
	var size := art.get_size()
	var cut := RIM * 0.47 * size.x / BOX_WIDE
	var xs := [0.0, size.x * 0.5 - cut.x, size.x * 0.5 + cut.x, size.x]
	var ys := [0.0, size.y * 0.5 - cut.y, size.y * 0.5 + cut.y, size.y]
	for at in SPOTS:
		var cell := Vector2i(roundi(at.x) + 1, roundi(at.y) + 1)
		var patch := Sprite2D.new()
		patch.texture = art
		patch.region_enabled = true
		patch.region_rect = Rect2(xs[cell.x], ys[cell.y], xs[cell.x + 1] - xs[cell.x], ys[cell.y + 1] - ys[cell.y])
		patch.position = patch.region_rect.get_center() - size * 0.5
		_lid.add_child(patch)
		_rust.append(patch)


func _write_on(sheet: Sprite2D, lines: PackedStringArray, area: Rect2, px: int) -> void:
	var text := _Pencil.new()
	text.lines = lines
	text.area = area
	text.px = px
	text.scale = Vector2.ONE / sheet.scale
	sheet.add_child(text)


func _shadow() -> void:
	var under := Sprite2D.new()
	under.texture = LightKit.soft_texture()
	under.scale = Vector2(RIM.x * 3.1, RIM.y * 3.1) / under.texture.get_size()
	under.position = BOX_AT + Vector2(9, 14)
	under.modulate = Color(0.02, 0.03, 0.05, 0.62)
	_strip.add_child(under)


func _run() -> void:
	_hold_player(true)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Sfx.play(&"guard_bowl_down", -8.0)
	await _bend(1.0)
	await _take_band_off()
	pressing = true
	_legend.template = RecorderLoop.text(_spec, "knock")
	await _loosened
	pressing = false
	_hand.dip = 0.0
	_legend.template = ""
	await _open_lid()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _raise(TALK_RAISE)
	await Story.play_and_wait(OPEN, false)
	await Story.play_and_wait(WHOSE, false)
	await _decide(CHOICE, CHOICES)
	await _raise(0.0)
	await _close_and_take()
	await _bend(0.0)
	_leave()


## 橡皮筋往旁邊拉開，放在桌上。
func _take_band_off() -> void:
	_hand.pose = CounterHand.Pose.GRIP
	_hand.goal = _band.position + Vector2(0, 26)
	await _hand.come(true)
	Sfx.play(&"felt_slide", -14.0)
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_band, "position", Vector2(556, 224), 0.5)
	tween.tween_property(_band, "rotation", 0.32, 0.5)
	tween.tween_property(_band, "scale", _band.scale / BAND_TAUT * 0.8, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_hand, "goal", Vector2(556, 250), 0.5)
	await tween.finished
	Sfx.play(&"felt_slide", -20.0)
	reach = BOX_AT + Vector2(150, 96)


func _open_lid() -> void:
	Sfx.play(&"can_tip", -4.0)
	for i in SPOTS.size():
		_jump[i] = 1.0
	await get_tree().create_timer(0.35).timeout
	_hand.pose = CounterHand.Pose.GRIP
	var grab := create_tween().set_trans(Tween.TRANS_CUBIC)
	grab.tween_property(_hand, "goal", BOX_AT + Vector2(0, RIM.y + 4.0), 0.3)
	await grab.finished
	await _turn_over(_lid, _inside, LID_AT, LID_BIG)
	await _hand.come(false)


## 一張翻到背面、換另一張：下緣往上掀。
func _turn_over(from: Sprite2D, to: Sprite2D, at: Vector2, big: float) -> void:
	var size := Vector2.ONE * BOX_WIDE / maxf(1.0, from.texture.get_width() if from.texture != null else 1.0)
	var middle := (from.position + at) * 0.5 - Vector2(0, 46)
	var up := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	up.tween_property(from, "scale:y", 0.0, 0.26)
	up.tween_property(from, "position", middle, 0.26)
	up.tween_property(_hand, "goal", middle, 0.26)
	await up.finished
	from.hide()
	from.scale = size
	to.position = middle
	to.scale = Vector2(size.x * big, 0.0)
	to.show()
	var down := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	down.tween_property(to, "scale:y", size.y * big, 0.3)
	down.tween_property(to, "position", at, 0.3)
	down.tween_property(_hand, "goal", at + Vector2(0, RIM.y * big), 0.3)
	await down.finished


## 蓋回去，整盒拿走。
func _close_and_take() -> void:
	_hand.pose = CounterHand.Pose.GRIP
	_hand.goal = _inside.position + Vector2(0, RIM.y * LID_BIG)
	await _hand.come(true)
	await _turn_over(_inside, _lid, BOX_AT, 1.0)
	Sfx.play(&"guard_bowl_down", -6.0)
	await get_tree().create_timer(0.15).timeout
	var away := Vector2(20, VIEW.y)
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	for thing: Node2D in [_base, _lid]:
		tween.tween_property(thing, "position", away, 0.55).as_relative()
	tween.tween_property(_hand, "goal", away, 0.55).as_relative()
	await tween.finished
	_hand.stay_out()


# ---------------------------------------------------------------------------
# 敲
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	_dip = maxf(0.0, _dip - delta * 9.0)
	for i in _jump.size():
		_jump[i] = maxf(0.0, _jump[i] - delta * 5.0)
	if _inside != null and not _inside.visible and _lid.scale.y > 0.0:
		_settle_lid()
	if not pressing or _blocked():
		return
	_move_hand(delta)
	_hand.pose = CounterHand.Pose.GRIP
	_hand.goal = _hand.goal.lerp(reach, 1.0 - exp(-22.0 * delta))
	_hand.dip = sin(_dip * PI) * DIP
	if _confirmed():
		knock()
	_clicked = false
	_idle += delta
	var hint := _idle > HINT_AFTER
	if hint and _hint.text == "":
		_hint.text = RecorderLoop.text(_spec, "hint")
	_hint.modulate.a = move_toward(_hint.modulate.a, 1.0 if hint else 0.0, delta * 3.0)


## 手底下的那個點；離邊太遠是 -1。
func spot() -> int:
	var best := -1
	var close := NEAR
	for i in SPOTS.size():
		var gap := (BOX_AT + SPOTS[i] * RIM).distance_to(reach)
		if gap < close:
			close = gap
			best = i
	return best


func knock() -> void:
	if _rest > 0.0:
		return
	_rest = KNOCK_GAP
	_dip = 1.0
	var at := spot()
	if at < 0:   # 敲在蓋子中間空空的，敲在桌上就是桌子
		if Rect2(BOX_AT - RIM, RIM * 2.0).has_point(reach):
			Sfx.play(&"block", -14.0, 0.0, 0, 0.55)
		else:
			Sfx.play(&"step_wood", -10.0)
		return
	_idle = 0.0
	if stuck[at] > 0:
		stuck[at] -= 1
		_flakes.shed(BOX_AT + SPOTS[at] * RIM)
		if at < _rust.size():
			create_tween().tween_property(_rust[at], "modulate:a", float(stuck[at]) / float(_spec["rust"][at]) * 0.8, 0.12)
		Sfx.play(&"block", -8.0, 0.0, 0, 0.62 + 0.1 * (3 - mini(3, stuck[at])))
		if stuck[at] > 0:
			return
		Sfx.play(&"latch_bolt", -10.0)
	else:
		Sfx.play(&"mat_metal", -6.0, 0.0, 0, 1.5)
	_jump[at] = 1.0
	if Array(stuck).max() == 0:
		_hint.modulate.a = 0.0
		_loosened.emit()


## 鬆了的那一邊被敲到就跳起來，再落回去。
func _settle_lid() -> void:
	var lean := Vector2.ZERO
	var up := 0.0
	for i in SPOTS.size():
		var hop := sin(_jump[i] * PI) * _jump[i]
		lean += SPOTS[i] * hop
		up += hop
	var loose := 0.0
	for left in stuck:
		loose += 1.0 if left == 0 else 0.0
	_lid.position = BOX_AT + Vector2(lean.x * 0.8, -minf(up, 2.0) * 2.6 - loose * 0.4)
	_lid.rotation = -lean.x * 0.012


## 敲下來的鏽屑：掉在盒子旁邊就留在桌上。
class _Flakes:
	extends Node2D
	const COLOURS: Array[Color] = [Color("6b3f26"), Color("8a5230"), Color("4a2d1f")]
	var _bits: Array[Dictionary] = []

	func shed(at: Vector2) -> void:
		var out := (at - BOX_AT).normalized()
		for i in 7:
			_bits.append({"at": at + Vector2(randf_range(-9, 9), randf_range(-5, 5)), "go": out * randf_range(20, 70) + Vector2(randf_range(-26, 26), randf_range(-14, 20)),
					"size": randf_range(0.7, 1.9), "tint": COLOURS[i % 3], "turn": randf() * TAU, "left": randf_range(0.16, 0.34)})

	func _process(delta: float) -> void:
		var moved := false
		for bit in _bits:
			if bit["left"] > 0.0:
				bit["left"] -= delta
				bit["at"] += bit["go"] * delta * 2.0
				moved = true
		if moved:
			queue_redraw()

	func _draw() -> void:
		for bit in _bits:
			var away := Vector2.from_angle(bit["turn"]) * float(bit["size"])
			var side := away.orthogonal() * 0.6
			draw_colored_polygon(PackedVector2Array([bit["at"] - away, bit["at"] + side, bit["at"] + away, bit["at"] - side * 0.7]), bit["tint"])


## 老賈用鉛筆寫的字：蓋子上的時間、裡面的名字。寫不下就縮小一點。
class _Pencil:
	extends Node2D
	var lines := PackedStringArray()
	var area := Rect2()
	var px := 14

	func _draw() -> void:
		var font := Typography.font(LedgerBook.HAND_FONT_ROLE)
		var size := px
		while size > 7 and Array(lines).any(func(line: String) -> bool: return LedgerBook.hand_width(font, line, size) > area.size.x - 12.0):
			size -= 1
		if lines.size() == 1:
			var at := area.get_center() + Vector2(-LedgerBook.hand_width(font, lines[0], size) * 0.5, size * 0.38)
			LedgerBook.handwrite(self, font, lines[0], at, size, PENCIL, 7)
			return
		for i in lines.size():
			LedgerBook.handwrite(self, font, lines[i], area.position + Vector2(8.0 + 2.0 * sin(i * 2.3), 18.0 + i * LINE_STEP), size, PENCIL, i * 53 + 7)

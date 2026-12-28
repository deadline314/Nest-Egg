class_name LanternCounter
extends CounterScreen
## 第五章後巷的燈籠近看（NE-614）：捏著底下的鐵框一段一段轉，鐵框的影子放大投在旁邊的牆上，銼過的缺口跟著滑過去。
## 轉的時候影子是糊的，停穩了才看得出是五道一組。八組都看清楚了才問要怎麼辦；沒有計時也沒有進度條。
## 老K說完那四十次以後再看一次（again）：只轉一段，數得出來。

const FOUND := &"ch5_t_lantern_found"
const LOOK := &"ch5_t_lantern_look"
const COUNT := &"ch5_t_lantern_count"
const CHOICE := &"ch5_t_lantern_choice"
const CHOICES: Dictionary[StringName, StringName] = {&"ch5_t_lantern_hang": &"hang", &"ch5_t_lantern_take": &"take"}

const LANTERN := ART + "lantern_close.png"
const HOOK := "res://art/props/bian_carry/wall_hook.png"
## 燈籠在圖上從上到下：木把和鐵絲、紙、鐵框（0～1）。
const HANDLE := 0.094
const RING := 0.944
const RING_WIDE := 0.49
const TALL := 288.0
const TOP := Vector2(196, 22)
## 提下來之前往上看這麼多，手才搆得到木把；牆要往上多畫一截。
const LOOK_HIGH := 84.0
const WALL_ABOVE := 110.0
const HOOK_TALL := 104.0
## 掛鉤圖上，木把靠著的地方（0～1）。
const CRADLE := Vector2(0.69, 0.82)
## 手捏著鐵框，左右各能帶多遠；帶這麼多像素轉一弧度。
const SWING := 31.0
const PER_RADIAN := 40.0
const TURN_SPEED := 78.0
const GROUPS := 8
## 正面左右各這麼多弧度以內、影子夠清楚，停這麼久就算看到了。
const IN_VIEW := 1.05
const CLEAR := 0.3
const READ_SECONDS := 0.3

## 每一組看清楚了沒有。
var read_groups := PackedByteArray()
## 已經聽過那四十次。
var again := false
var turned := 0.35
var _spin := 0.0
var _soft := 1.0
var _swing := 0.0
var _swing_speed := 0.0
var _seen_for := PackedFloat32Array()
var _held := false
var _along := 0.0
var _idle := 0.0
var _time := 0.0
var _wall: ColorRect
var _light: ShaderMaterial
var _lamp: Node2D
var _handle: Sprite2D
var _ring: Node2D

signal _all_read


static func scene_ids() -> PackedStringArray:
	return PackedStringArray([FOUND, LOOK, COUNT, CHOICE] + CHOICES.keys())


func _build_counter() -> void:
	_strip.position = Vector2.ZERO
	_strip.modulate.a = 0.0
	_wall = ColorRect.new()
	_wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wall.position.y = -WALL_ABOVE
	_wall.size = Vector2(VIEW.x, 480.0 + WALL_ABOVE)
	_light = ShaderMaterial.new()
	_light.shader = preload("res://game/minigames/counter/lantern_wall.gdshader")
	_light.set_shader_parameter(&"wall", _art(ART + "alley_brick.webp"))
	_light.set_shader_parameter(&"above", WALL_ABOVE)
	_light.set_shader_parameter(&"groups", float(GROUPS))
	_wall.material = _light
	_strip.add_child(_wall)
	var art := _art(LANTERN)
	_lamp = Node2D.new()
	_lamp.position = TOP
	_strip.add_child(_lamp)
	var hook := Sprite2D.new()
	hook.texture = _art(HOOK)
	if hook.texture != null:
		hook.scale = Vector2.ONE * HOOK_TALL / hook.texture.get_height()
		hook.centered = false
		hook.offset = -CRADLE * hook.texture.get_size()
	hook.position = TOP + Vector2(0, 13)
	hook.modulate = Color(0.62, 0.56, 0.5)
	_strip.add_child(hook)
	_strip.move_child(hook, _lamp.get_index())   # 木把在鉤子前面
	if art != null:
		_handle = _slice(art, 0.0, HANDLE)
		_slice(art, HANDLE, 1.0)
		_ring = _Ring.new()
		_ring.position.y = RING * TALL
		(_ring as _Ring).size = Vector2(RING_WIDE * TALL * art.get_width() / art.get_height(), (1.0 - RING) * TALL)
		_lamp.add_child(_ring)
	read_groups.resize(GROUPS)
	_seen_for.resize(GROUPS)
	_show_light()


func _slice(art: Texture2D, from: float, to: float) -> Sprite2D:
	var part := Sprite2D.new()
	part.texture = art
	part.region_enabled = true
	part.region_rect = Rect2(0, art.get_height() * from, art.get_width(), art.get_height() * (to - from))
	part.centered = false
	part.scale = Vector2.ONE * TALL / art.get_height()
	part.offset.x = -art.get_width() * 0.5
	part.position.y = TALL * from
	_lamp.add_child(part)
	return part


## 不是桌面升上來：湊近牆上的燈籠。
func _come_close(near: bool) -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_strip, "modulate:a", 1.0 if near else 0.0, BEND_SECONDS * 0.7)
	tween.tween_property(_strip, "scale", Vector2.ONE if near else Vector2.ONE * 0.86, BEND_SECONDS).from(Vector2.ONE * (0.86 if near else 1.0))
	tween.tween_property(_strip, "position", Vector2.ZERO if near else VIEW * 0.07, BEND_SECONDS).from(VIEW * 0.07 if near else Vector2.ZERO)
	tween.tween_property(_blur.material, "shader_parameter/amount", 1.0 if near else 0.0, BEND_SECONDS)
	await tween.finished


func _run() -> void:
	_hold_player(true)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_hand.pose = CounterHand.Pose.PINCH
	_hand.spread = 0.8
	_hand.height = 0.5
	_hand.lamp = TOP + Vector2(0, 110)
	_swing_speed = 0.5   # 風吹著，自己在晃
	_follow_hand()
	await _come_close(true)
	await _hand.come(true)
	_pinch(true)
	await get_tree().create_timer(0.7).timeout   # 手扶著，它才停下來
	if again:
		await _look_again()
	else:
		await _raise(TALK_RAISE * 0.5)
		await Story.play_and_wait(FOUND, false)
		await _raise(0.0)
		await _turn_it()
	_leave()


func _turn_it() -> void:
	_pinch(false)
	pressing = true
	_legend.template = RecorderLoop.text(_spec, "turn")
	await _all_read
	_legend.template = ""
	_pinch(true)
	pressing = false
	_spin = 0.0
	create_tween().tween_property(_hint, "modulate:a", 0.0, 0.2)
	await get_tree().create_timer(0.6).timeout
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _raise(TALK_RAISE * 0.5)
	await Story.play_and_wait(LOOK, false)
	await _decide(CHOICE, CHOICES)
	await _raise(0.0)
	_pinch(false)
	if _choice == &"take":
		await _take_down()
	else:
		await _hand.come(false)
	await _come_close(false)


func _look_again() -> void:
	var from := turned
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(part: float) -> void:
		_along = lerpf(-SWING, SWING, part)
		_spin = 0.9 * sin(part * PI)
		turned = from + part * 2.0 * SWING / PER_RADIAN, 0.0, 1.0, 1.7)
	await tween.finished
	_spin = 0.0
	await get_tree().create_timer(0.9).timeout
	await _raise(TALK_RAISE * 0.5)
	await Story.play_and_wait(COUNT, false)
	await _raise(0.0)
	_pinch(false)
	await _hand.come(false)
	await _come_close(false)


## 握住木把往上提，離開鉤子，連光一起拿走。
func _take_down() -> void:
	await _hand.come(false)
	_hand.pose = CounterHand.Pose.GRIP
	_hand.height = 0.1
	_along = NAN
	await _raise(-LOOK_HIGH)
	_hand.goal = TOP + Vector2(30, 14 + LOOK_HIGH)
	await _hand.come(true)
	Sfx.play(&"brush_chain", -8.0)
	for step: Array in [[Vector2(0, -12), 0.22], [Vector2(-46, 290), 0.62]]:
		var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if step[1] < 0.3 else Tween.EASE_IN)
		tween.tween_property(_lamp, "position", step[0], step[1]).as_relative()
		tween.tween_property(_hand, "goal", step[0], step[1]).as_relative()
		await tween.finished
	_hand.stay_out()


func _pinch(on: bool) -> void:
	if on == _held:
		return
	_held = on
	_hand.spread = -0.15 if on else 0.55
	if on:
		Sfx.play(&"mat_metal", -20.0, 0.1)


# ---------------------------------------------------------------------------
# 轉
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	if pressing and not _blocked():
		_steer(delta)
	elif not _held:
		_spin = lerpf(_spin, 0.0, 1.0 - exp(-3.0 * delta))
	# 掛著的東西：手沒扶著就晃，扶著就停。
	_swing_speed += (-_swing * 14.0 - _swing_speed * (9.0 if _held else 0.5)) * minf(delta, 0.03)
	_swing += _swing_speed * minf(delta, 0.03)
	var blurred := clampf(absf(_spin) / 1.3 + absf(_swing_speed) * 2.4, 0.0, 1.0)
	_soft = lerpf(_soft, blurred, 1.0 - exp(-(22.0 if blurred > _soft else 4.5) * delta))
	_show_light()
	if is_finite(_along):
		_follow_hand()


func _steer(delta: float) -> void:
	var mouse := _view.get_local_mouse_position()
	var move := 0.0
	if _mouse.is_finite():
		move = (mouse.x - _mouse.x) * 0.45
	_mouse = mouse
	move += Input.get_axis(&"ui_left", &"ui_right") * TURN_SPEED * delta
	var before := _along
	_along = clampf(_along + move, -SWING, SWING)
	_pinch(_held_down())
	if _held:
		var step := (_along - before) / PER_RADIAN
		turned += step
		_spin = lerpf(_spin, step / maxf(delta, 0.001), 1.0 - exp(-20.0 * delta))
	else:
		_spin = lerpf(_spin, 0.0, 1.0 - exp(-3.0 * delta))
		turned += _spin * delta
	_idle = 0.0 if absf(_spin) > 0.05 else _idle + delta
	_read(delta)
	var hint := _idle > HINT_AFTER
	if hint and _hint.text == "":
		_hint.text = RecorderLoop.text(_spec, "hint")
	_hint.modulate.a = move_toward(_hint.modulate.a, 1.0 if hint else 0.0, delta * 3.0)


## 停穩了、轉到看得見那一面的，才算看清楚。
func _read(delta: float) -> void:
	if _soft > CLEAR:
		return
	for i in GROUPS:
		if read_groups[i] == 0 and absf(angle_difference(0.0, i * TAU / GROUPS + turned)) < IN_VIEW:
			_seen_for[i] += delta
			if _seen_for[i] >= READ_SECONDS:
				read_groups[i] = 1
	if not read_groups.has(0):
		_all_read.emit()


func _follow_hand() -> void:
	var tilt := Vector2(0.0, TALL * 0.985).rotated(_lamp.rotation)
	_hand.goal = _strip.position + TOP + tilt + Vector2(_along, 0.0 if _held else 7.0)
	_hand.height = move_toward(_hand.height, 0.12 if _held else 0.4, 0.05)


func _show_light() -> void:
	_lamp.rotation = _swing * 0.5
	if _handle != null:   # 掛著的木把跟著轉，看過去就變窄
		_handle.scale.x = absf(_handle.scale.y) * maxf(0.24, absf(cos(turned - 0.35)))
		(_ring as _Ring).turned = turned
	var flame := 0.97 + 0.03 * sin(_time * 7.3) * sin(_time * 3.1)
	_light.set_shader_parameter(&"turn", turned)
	_light.set_shader_parameter(&"soft", _soft)
	_light.set_shader_parameter(&"lamp", _lamp.position + Vector2(-_lamp.rotation * TALL * 0.7, TALL * 0.7))
	_light.set_shader_parameter(&"rim", Vector2(446.0 - _swing * 210.0, 96.0) + (_lamp.position - TOP) * 1.3)
	_light.set_shader_parameter(&"flame", flame * (1.0 - smoothstep(20.0, 300.0, _lamp.position.y - TOP.y)))


## 燈籠底下的鐵框：下緣銼過的缺口，轉到前面才看得到。
class _Ring:
	extends Node2D
	var size := Vector2(64, 18)
	var turned := 0.0:
		set(value):
			turned = value
			queue_redraw()

	func _draw() -> void:
		var radius := size.x * 0.5
		for group in GROUPS:
			for mark in 5:
				var at := wrapf(group * TAU / GROUPS + (mark - 2) * 0.088 + turned, -PI, PI)
				if absf(at) > 1.35:
					continue
				var x := sin(at) * radius
				draw_line(Vector2(x, size.y + 0.5), Vector2(x, size.y - 7.0), Color(1.0, 0.74, 0.4, 0.9 * cos(at)), 1.1, true)

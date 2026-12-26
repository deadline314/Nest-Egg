class_name JanusHall
extends Node2D
## 守門人的門禁大廳（NE-608）裡跟著流程走的東西：地上兩頭的等待燈條，與牆上那個大鐘。
## 燈條：叫號時亮黃，人退到線後就暗下來；人還在線內，要推人之前會閃。
## 大鐘停在差一刻十二點。分針打得動，打三下走到十二點，他就會去吃飯（整場一次）。

signal noon

const CLOCK := "res://art/weapons/janus_gantry/clock.png"
const FACE := 22.0
## 鐘掛在離地多高、離他的位置多遠。
const CLOCK_AT := Vector2(-104.0, -138.0)
## 紅龍柱排出來的那條隊伍，離他的位置多遠。
const QUEUE_AT := Vector2(-365.0, -40.0)
const HITS := 3
const HIT_GAP := 0.12
const START := -PI * 0.5
const LAMPS := 5
const LAMP_STEP := 7.0
const OFF := Color("2a2f36")

var clock_hits := 0

var _boss: JanusBoss
var _line := 150.0
var _clock: Hurtbox
var _face: Node2D
var _texture: Texture2D
var _swing := 0.0
var _speed := 0.0
var _since_hit := 1.0


func setup(boss: JanusBoss) -> void:
	_boss = boss
	_line = float(boss.config["line"])
	name = "Hall"
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 2
	global_position = boss.anchor()
	_texture = RigLibrary.optional_texture(CLOCK)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var health := HealthComponent.new()
	add_child(health)
	health.setup(9999, 0.0)
	_clock = Hurtbox.new()
	add_child(_clock)
	_clock.setup(Combat.Team.ENEMY, health, Vector2(FACE * 1.8, FACE * 1.8))
	_clock.hit_material = &"metal"
	_clock.position = CLOCK_AT
	_clock.hit_received.connect(func(_info: DamageInfo) -> void: _push_hand())


## 已經走到十二點（或鐘在牆外）就不再動。
func finish_clock() -> void:
	clock_hits = HITS
	_clock.enabled = false


## 門架停了、或讀檔時早就停了：鐘和燈條是大廳的東西，留在牆上。
func stay_behind() -> void:
	_boss = null
	finish_clock()
	reparent.call_deferred(get_parent().get_parent())


func _push_hand() -> void:
	if clock_hits >= HITS or _since_hit < HIT_GAP:
		return
	_since_hit = 0.0
	clock_hits += 1
	_swing = -TAU / 12.0  # 指針跳過去，彈兩下才停
	Sfx.play(&"gate_clock_hit")
	if clock_hits >= HITS:
		_clock.set_deferred(&"monitorable", false)
		Sfx.play(&"gate_clock_noon")
		noon.emit()


func _process(delta: float) -> void:
	_since_hit += delta
	_speed += (-_swing * 260.0 - _speed * 9.0) * delta
	_swing += _speed * delta
	queue_redraw()


func _draw() -> void:
	for side: int in [-1, 1]:
		_draw_lamps(side)
	_draw_clock()


## 線後那一塊地嵌著五顆小燈，從線往外排。
func _draw_lamps(side: int) -> void:
	var live := _boss.lamp_color(side) if is_instance_valid(_boss) else OFF
	for i in LAMPS:
		var at := Vector2(side * (_line + 4.0 + i * LAMP_STEP), -0.5)
		draw_line(at - Vector2(2.6, 0.0), at + Vector2(2.6, 0.0), Color("14171b"), 2.4)
		draw_line(at - Vector2(1.7, 0.4), at + Vector2(1.7, -0.4), live, 1.2, true)


func _draw_clock() -> void:
	var at := CLOCK_AT
	if _texture != null:
		var size := _texture.get_size() * JanusGantry.DENSITY
		draw_texture_rect(_texture, Rect2(at - size * 0.5, size), false)
	else:
		draw_circle(at, FACE, JanusGantry.DARK, true, -1.0, true)
		draw_circle(at, FACE - 2.0, Color("8d8a7c"), true, -1.0, true)
		for i in 12:
			var ray := Vector2.from_angle(TAU * i / 12.0)
			draw_line(at + ray * (FACE - 6.0), at + ray * (FACE - 3.5), JanusGantry.DARK, 1.4, true)
	var minute := START - TAU * 0.25 + TAU * (0.25 * clock_hits / HITS) + _swing
	var hour := START - TAU / 12.0 * 0.25 * (1.0 - float(clock_hits) / HITS)
	draw_line(at - Vector2.from_angle(hour) * 2.0, at + Vector2.from_angle(hour) * FACE * 0.48, JanusGantry.DARK, 2.2, true)
	draw_line(at - Vector2.from_angle(minute) * 3.0, at + Vector2.from_angle(minute) * FACE * 0.74, JanusGantry.DARK, 1.4, true)
	draw_circle(at, 1.6, JanusGantry.DARK, true, -1.0, true)

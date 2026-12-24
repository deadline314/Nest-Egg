class_name JanusFootholds
extends Node2D
## 守門人第二段卡住時（NE-608）可以踩的東西，以及頂上的通訊器。卡在哪一步，能踩的就不一樣：
## 放行：橫桿一上一下，踩上去會被抬到頂；掃描：手臂一低一高掃個不停，踩上去跟著升降；叫號：什麼都沒有；吃飯：手臂放平，什麼都不動。
## 盾架掉下來之後那一片也由這裡畫在地上。

signal torn

const DECK := 5.0
const BAR_DECK := Vector2(38.0, DECK)
const ARM_DECK := Vector2(46.0, DECK)
const ROOF_DECK := Vector2(78.0, DECK)
## 橫桿一輪：抬、停、砸下來、停。
const BAR_CYCLE := 3.2
const BAR_RISE := 1.1
const BAR_HOLD := 0.7
const BAR_SLAM := 0.18
const BEAM_CYCLE := 1.3
const BEAM_SWEEP := 0.35
const BEAM_REACH := 170.0
const LOW := 8.0
const HIGH := 37.0
const TEAR_TIME := 1.1
const PROMPT := {"zh": "{interact} 扯下通訊器", "ja": "{interact} 通信機をもぎ取る", "en": "{interact} Tear off the transmitter"}

var _boss: JanusBoss
var _step: StringName = &""
var _time := 0.0
var _decks: Dictionary[StringName, AnimatableBody2D] = {}
var _comm: BossHoldPoint
var _strike: BossStrikeArea
var _beam := -1
var _shield: Sprite2D


func setup(boss: JanusBoss) -> void:
	_boss = boss
	name = "Footholds"
	_decks = {&"bar": _deck(BAR_DECK), &"arm": _deck(ARM_DECK), &"roof": _deck(ROOF_DECK)}
	_strike = BossStrikeArea.new()
	add_child(_strike)
	_strike.setup(Combat.Team.ENEMY, &"janus_scan")
	_comm = BossHoldPoint.new()
	_comm.setup(TEAR_TIME, str(PROMPT.get(Story.language, PROMPT["zh"])), "prop")
	_comm.top_level = true
	_comm.completed.connect(func() -> void: torn.emit())
	add_child(_comm)


func _deck(size: Vector2) -> AnimatableBody2D:
	var body := AnimatableBody2D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	body.sync_to_physics = false
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = size
	shape.shape = box
	shape.one_way_collision = true
	shape.position = Vector2(0.0, size.y * 0.5)
	body.add_child(shape)
	add_child(body)
	return body


func start(step: StringName) -> void:
	_step = step
	_time = 0.0
	_beam = -1
	_set_deck(&"roof", true)
	_set_deck(&"bar", step == &"pass")
	_set_deck(&"arm", step in [&"scan", &"lunch"])
	_comm.done = false
	_comm.enabled = true
	_place()


func stop() -> void:
	_step = &""
	for id in _decks:
		_set_deck(id, false)
	_comm.enabled = false
	_strike.disarm()


func _set_deck(id: StringName, on: bool) -> void:
	_decks[id].collision_layer = Layers.PLATFORM if on else 0


## 人還在門架上就先不放手，不在半空中把台階抽走。
func is_occupied() -> bool:
	var player := _boss._target()
	return player != null and absf(player.global_position.x - _boss.global_position.x) < 90.0 and player.global_position.y < _boss.global_position.y - 24.0


func tick(delta: float) -> void:
	_time += delta
	match _step:
		&"scan":
			_beams()
		&"call":
			if fmod(_time, 3.0) < delta:
				_boss._call_backup()
	_place()


func _place() -> void:
	var gantry := _boss.gantry
	var tip := JanusGantry.BAR_PIVOT + Vector2.from_angle(gantry.bar_angle()) * 52.0
	_decks[&"bar"].position = gantry.mirror(tip + Vector2(0.0, -4.0))
	_decks[&"arm"].position = gantry.mirror(gantry.arm_point(0.5) + Vector2(0.0, -6.0))
	_decks[&"roof"].position = Vector2(0.0, -JanusGantry.TOP)
	_comm.global_position = gantry.comm_point()


## 橫桿照拍子走：慢慢抬、停一下、砸下來。
func lift_goal() -> float:
	var t := fmod(_time, BAR_CYCLE)
	return 1.0 if t < BAR_RISE + BAR_HOLD else 0.0


func _beams() -> void:
	var index := int(_time / BEAM_CYCLE)
	var t := fmod(_time, BEAM_CYCLE)
	var gantry := _boss.gantry
	if index != _beam:
		_beam = index
		_strike.disarm()
		gantry.scan_height = LOW if index % 2 == 0 else HIGH
		Sfx.play(&"gate_scan_aim")
	var warn := BEAM_CYCLE - BEAM_SWEEP
	if t < warn:
		_boss.show_beam(BEAM_REACH, t / warn, true)
		return
	var extent := BEAM_REACH * (t - warn) / BEAM_SWEEP
	var lens := _boss.to_local(gantry.scan_point())
	var center := Vector2(lens.x + _boss.facing * extent * 0.5, -gantry.scan_height)
	if _strike.is_armed():
		_strike.reshape(Vector2(maxf(1.0, extent), 6.0), center)
	else:
		_strike.arm(1, Vector2(1.0, 6.0), center)
		Sfx.play(&"gate_scan")
	_boss.show_beam(extent, 1.0, false)


## 兩根螺栓都掉了：盾架往前倒在地上，留在原地。
func drop_shield() -> void:
	if _shield != null:
		return
	_shield = Sprite2D.new()
	_shield.texture = RigLibrary.optional_texture(JanusGantry.ART % "shield_down")
	_shield.scale = Vector2.ONE * JanusGantry.DENSITY
	_shield.top_level = true
	_shield.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_shield.z_index = WorldLayers.CHARACTERS_BOTTOM - 1
	add_child(_shield)
	var from := _boss.global_position + _boss.gantry.mirror(Vector2(44.0, -28.0))
	_shield.global_position = from
	_shield.rotation = -_boss.facing * PI * 0.5
	var fall := create_tween().set_parallel()
	fall.tween_property(_shield, ^"rotation", 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(_shield, ^"global_position", from + Vector2(_boss.facing * 20.0, 22.0), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.chain().tween_callback(func() -> void:
		Fx.dust(_shield.global_position + Vector2(0.0, 6.0), 12, 110.0)
		Sfx.play(&"load_land")
		Feel.shake_strength(4.0, 0.25))

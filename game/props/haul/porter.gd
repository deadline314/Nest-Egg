class_name HaulPorter
extends Node2D
## 搬人的灰衣人（NE-559）：身體、手上的傘、腰上的燈籠與哨子。這裡只管他的樣子與哪裡打得到；要做什麼由 HaulEncounter 決定。
## 他沒有生命值：打到身體只會讓他頓一下。傘與燈籠各有自己的耐用度，壞了就不再有。

signal flinched
signal umbrella_broken
signal lantern_broken

## 手與傘的擺法：front、back 是兩隻手掌離腳底中點的位置（面向右），umbrella 是傘面朝哪（弧度，0 是撐在頭上、正的往前倒）、
## 拿傘的是哪一隻手，pose 是身體姿勢。空的手垂著。
const STANCES := {
	&"stand": {"pose": &"idle", "front": Vector2(8, -26), "hold": &"", "lantern": &"front", "tilt": 0.0},
	&"over": {"pose": &"idle", "front": Vector2(9, -27), "lantern": &"front", "back": Vector2(14, -41), "hold": &"back", "tilt": -0.26},
	&"shield": {"pose": &"idle", "back": Vector2(11, -39), "front": Vector2(11, -36), "hold": &"back", "tilt": 1.35},
	&"spread": {"pose": &"idle", "front": Vector2(14, -52), "back": Vector2(4, -53), "hold": &"back", "tilt": -0.5},
	&"grab": {"pose": &"run", "front": Vector2(14, -44), "back": Vector2(13, -40), "hold": &"", "tilt": 0.0},
	&"float": {"pose": &"jump", "back": Vector2(7, -59), "hold": &"back", "tilt": -0.1},
	&"swing": {"pose": &"idle", "front": Vector2(13, -55), "back": Vector2(13, -40), "hold": &"back", "tilt": -0.26},
	&"pull": {"pose": &"idle", "front": Vector2(9, -38), "back": Vector2(11, -40), "hold": &"", "tilt": 0.0},
	&"carry": {"pose": &"walk", "front": Vector2(12, -40), "back": Vector2(11, -40), "hold": &"back", "tilt": 0.42},
	&"call": {"pose": &"idle", "front": Vector2(7, -51), "back": Vector2(13, -40), "hold": &"back", "tilt": -0.26},
	&"block": {"pose": &"idle", "front": Vector2(13, -43), "back": Vector2(-12, -41), "hold": &"", "tilt": 0.0},
	&"bent": {"pose": &"stoop", "hold": &"", "tilt": 0.0},
	&"tend": {"pose": &"idle", "front": Vector2(14, -46), "back": Vector2(12, -44), "hold": &"", "tilt": 0.0},
	&"cover": {"pose": &"idle", "back": Vector2(14, -45), "hold": &"back", "tilt": 0.35},
	&"undress": {"pose": &"idle", "front": Vector2(5, -40), "back": Vector2(3, -41), "hold": &"", "tilt": 0.0},
	&"lay": {"pose": &"stoop", "front": Vector2(12, -23), "back": Vector2(10, -22), "hold": &"", "tilt": 0.0},
	&"give": {"pose": &"low_kneel", "front": Vector2(13, -20), "back": Vector2(15, -17), "hold": &"", "lantern_at": Vector2(-15.0, -11.6), "closed_at": Vector2(-2.0, -3.0), "closed_tilt": 1.5, "tilt": 0.0},
}
## 扛著人時，她的腰擱在肩膀前緣、比肩關節高一點。
const ON_SHOULDER := Vector2(5.0, -4.0)
const UMBRELLA := {"whole": ["res://art/environment/scene_props/bian_carry/bian_umbrella_open.png", Rect2(), 59.0],
	"broken": ["res://art/environment/scene_props/ch2_medic_transport/ch2_medic_transport__broken_umbrella.png", Rect2(), 54.0]}
const CLOSED := ["res://art/environment/scene_props/bian_carry/bian_umbrella_closed.png", Rect2(), 8.3]
const LANTERN_ART := "res://art/environment/scene_props/bian_carry/bian_lantern.png"
const LANTERN_AT := Vector2(-2.0, -30.0)
const HANDLE_FROM := 0.845   ## 傘圖從這裡以下是握把
const LANTERN_WIDTH := 5.45
const LANTERN_COLOR := Color(1.0, 0.7, 0.36)
const LANTERN_ENERGY := 4.0
## 燈籠紙的亮度：不要亮成一顆黃球。
const LANTERN_TINT := Color(0.4, 0.35, 0.33)
const CANOPY_REACH := 31.0   ## 傘面中心離握把多遠
const TURN_SPEED := 9.0
const BARE_TINT := Color(0.46, 0.47, 0.5)
const OPEN_WAIT := 1.2   ## 撐傘最多等手舉多久
## 每隔這麼久身體才會再頓一下：一直開槍也不能把他釘在原地。
const FLINCH_REST := 5.0

var actor: CutsceneActor
var umbrella_whole := true
var lantern_whole := true
var stance: StringName = &"over"
var shown := 1.0
## 外套脫了多少（0～1）。
## ponytail: 還沒有「沒穿外套」的圖，先整個人壓暗；圖到了改成換外觀。
var bare := 0.0
## 沒有傘、燈籠與哨子的同伴。
var plain := false

var _umbrella: Sprite2D
var _closed: Sprite2D
var _handle: Sprite2D   ## 握把那一截：夾在手掌與手指後面，拳頭才像包住它
var _lantern: Sprite2D
var _light: PointLight2D
var _body_box: Hurtbox
var _canopy_box: Hurtbox
var _opening := 0.0
var _lantern_box: Hurtbox
var _tilt := 0.0
var _swing := 0.0
var _last_x := 0.0
var _flinch_rest := 0.0


func setup(rig_id: String, durability: Dictionary) -> bool:
	actor = CutsceneActor.new()
	actor.process_mode = Node.PROCESS_MODE_INHERIT
	add_child(actor)
	if not actor.setup(&"greycoat", rig_id, "", 1.0, ""):
		push_error("[HaulPorter] 找不到外觀 %s" % rig_id)
		return false
	actor.rig.use_level_lighting = true
	process_priority = 1   # 等演員這一格的手算完，傘才放上去
	_umbrella = _picture(UMBRELLA["whole"], Vector2(0.4976, 0.887), 7)
	_handle = _picture([UMBRELLA["whole"][0], Rect2(0.44, HANDLE_FROM, 0.12, 1.0 - HANDLE_FROM), 59.0 * 0.12], Vector2(0.48, (0.887 - HANDLE_FROM) / (1.0 - HANDLE_FROM)), -7)
	_umbrella.region_enabled = true
	_umbrella.region_rect = Rect2(Vector2.ZERO, _umbrella.texture.get_size() * Vector2(1.0, HANDLE_FROM))
	_closed = _picture(CLOSED, Vector2(0.5, 0.1), 7)
	_closed.hide()
	_lantern = _picture([LANTERN_ART, Rect2(), LANTERN_WIDTH], Vector2(0.5, 0.035), 6)
	_light = LightKit.create_point_light(LANTERN_COLOR, 72.0, LANTERN_ENERGY)
	_lantern.add_child(_light)
	_light.scale = Vector2.ONE / _lantern.scale
	_light.position = Vector2(0.0, _lantern.texture.get_height() * 0.715)
	_body_box = _box(1000, Vector2(14, 46), &"canopy")
	_body_box.position = Vector2(0, -24)
	_body_box.health.damaged.connect(_on_body_hit)
	_canopy_box = _box(int(durability.get("umbrella", 90)), Vector2(9, 52), &"canopy")
	_canopy_box.health.died.connect(func(_info: Variant = null) -> void: break_umbrella())
	_canopy_box.health.damaged.connect(func(info: DamageInfo) -> void: _drip(info))
	_lantern_box = _box(int(durability.get("lantern", 12)), Vector2(10, 14), &"glass")
	_lantern_box.health.died.connect(func(_info: Variant = null) -> void: break_lantern())
	return true


func _picture(entry: Array, grip: Vector2, layer: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = LitTextures.load_texture(entry[0])
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.centered = false
	var size := sprite.texture.get_size()
	var region: Rect2 = entry[1]
	if region.has_area():
		var part := AtlasTexture.new()
		part.atlas = RigLibrary.texture(entry[0])
		part.region = Rect2(region.position * size, region.size * size)   # 比例：匯入時貼圖可能縮過
		sprite.texture = part
		size = part.region.size
	sprite.scale = Vector2.ONE * (float(entry[2]) / size.x)
	sprite.offset = -size * grip
	sprite.z_index = layer
	add_child(sprite)
	return sprite


func _box(points: int, size: Vector2, material_id: StringName) -> Hurtbox:
	var health := HealthComponent.new()
	add_child(health)
	health.setup(points, 0.0)
	var box := Hurtbox.new()
	add_child(box)
	box.setup(Combat.Team.ENEMY, health, size)
	box.hit_material = material_id
	return box


func _on_body_hit(info: DamageInfo) -> void:
	_body_box.health.heal(1000)
	Fx.burst(info.contact_point if info.contact_point.is_finite() else global_position + Vector2(0, -30), Color(0.5, 0.53, 0.56), 3, 60.0, 0.3)
	if _flinch_rest <= 0.0:
		_flinch_rest = FLINCH_REST
		flinched.emit()


func _drip(info: DamageInfo) -> void:
	var at := info.contact_point if info.contact_point.is_finite() else _canopy_box.global_position
	Fx.burst(at, Color(0.66, 0.74, 0.82), 5, 90.0, 0.35)


func break_umbrella(quiet := false) -> void:
	if not umbrella_whole:
		return
	umbrella_whole = false
	var region := _umbrella
	_umbrella = _picture(UMBRELLA["broken"], Vector2(0.5, 0.97), 7)
	_umbrella.global_transform = Transform2D(region.global_rotation, _umbrella.scale, 0.0, region.global_position)
	region.queue_free()
	_canopy_box.enabled = false
	if quiet:
		return
	Fx.burst(_canopy_box.global_position, Color(0.1, 0.11, 0.14), 16, 150.0, 0.7)
	Sfx.play(&"umbrella_break")
	umbrella_broken.emit()


func break_lantern(quiet := false) -> void:
	if not lantern_whole:
		return
	lantern_whole = false
	_lantern_box.enabled = false
	_light.hide()
	_lantern.modulate = Color(0.16, 0.15, 0.15)
	if quiet:
		return
	Fx.sparks(_lantern.global_position, LANTERN_COLOR, 12, 130.0, 0.4)
	Sfx.play(&"glass_break", -4.0)
	lantern_broken.emit()


## time 是 0 就是直接擺成那樣（他還沒被看到），不出聲。
func take(next: StringName, time := 0.2) -> void:
	var entry: Dictionary = STANCES[next]
	var opens: bool = entry["hold"] != &""
	var was_open: bool = STANCES[stance]["hold"] != &"" and _opening <= 0.0
	if opens and not was_open:
		_opening = maxf(_opening, OPEN_WAIT) if time > 0.0 else 0.0
	elif not opens:
		_opening = 0.0
		if was_open:
			_umbrella_sound(&"umbrella_close", time)
	stance = next
	if actor.pose != entry["pose"]:
		actor.set_pose(entry["pose"])
	for hand: String in ["front", "back"]:
		if not entry.has(hand):
			actor.set_hand_target({"hand": hand, "release": true, "time": time})
			continue
		var at: Vector2 = entry[hand]
		var toward := Vector2(at.x * actor.facing, at.y)
		var angle := (at - Vector2(-2, -48)).angle()
		actor.set_hand_target({"hand": hand, "space": "actor", "to": [toward.x, toward.y], "time": time,
			"angle": angle if actor.facing > 0 else PI - angle, "grip": StringName(hand) in [entry["hold"], entry.get("lantern", &"")] and actor.rig.has_hand_grip(StringName(hand))})   # 沒有握拳圖的外觀張著手拿


func _umbrella_sound(id: StringName, time := 1.0) -> void:
	if time > 0.0 and umbrella_whole and not plain and visible and shown > 0.0:
		Sfx.play(id)


## 手舉到位才撐開：蹲著的人先站起來，傘不會自己先飄在頭上。
func _wait_for_hand(entry: Dictionary, delta: float) -> void:
	var hold: StringName = entry["hold"]
	if _opening <= 0.0 or hold == &"":
		return
	_opening -= delta
	var at := actor.hand_contact_global(hold)
	var goal: Vector2 = entry[String(hold)]
	if at.is_finite() and at.distance_to(actor.global_position + Vector2(goal.x * actor.facing, goal.y)) < 5.0:
		_opening = 0.0
	if _opening <= 0.0:
		_umbrella_sound(&"umbrella_open")


func face(direction: int) -> void:
	if direction != 0 and direction != actor.facing:
		actor.face(direction)
		take(stance, 0.12)   # 手的位置跟著換邊


func facing() -> int:
	return actor.facing


func walking(on: bool) -> void:
	var pose: StringName = &"walk" if on else STANCES[stance]["pose"]
	if actor.pose != pose:
		actor.set_pose(pose)


## 打得到打不到：扛著人、不在場的時候都打不到。
func reachable(on: bool) -> void:
	_body_box.enabled = on
	_canopy_box.enabled = on and umbrella_whole
	_lantern_box.enabled = on and lantern_whole


## 走進暗處或從暗處走出來。燈籠的光留著，先看得到光才看得到人。
func show_body(amount: float) -> void:
	shown = clampf(amount, 0.0, 1.0)
	var tint := Color(shown, shown, shown, smoothstep(0.0, 0.6, shown))
	actor.modulate = tint * Color.WHITE.lerp(BARE_TINT, bare)
	_umbrella.modulate = tint
	_closed.modulate = tint


func show_lantern(amount: float) -> void:
	_light.energy = LANTERN_ENERGY * amount
	if lantern_whole:
		_lantern.modulate = Color(LANTERN_TINT, amount)


func shoulder() -> Vector2:
	return actor.rig.bone(&"arm_front_upper").global_position + Vector2(ON_SHOULDER.x * actor.facing, ON_SHOULDER.y)


func canopy() -> Vector2:
	return _umbrella.global_position + Vector2.UP.rotated(_umbrella.global_rotation) * CANOPY_REACH


func _process(delta: float) -> void:
	_flinch_rest = maxf(0.0, _flinch_rest - delta)
	var side := actor.facing
	var entry: Dictionary = STANCES[stance]
	_wait_for_hand(entry, delta)
	var hold: StringName = entry["hold"] if _opening <= 0.0 else &""
	_umbrella.visible = hold != &"" and not plain
	_closed.visible = hold == &"" and umbrella_whole
	_handle.visible = _umbrella.visible and umbrella_whole
	_lantern.visible = not plain
	var goal := float(entry["tilt"]) * side
	_tilt = lerp_angle(_tilt, goal, 1.0 - exp(-TURN_SPEED * delta))
	if hold != &"":
		var at := actor.hand_contact_global(hold)
		if at.is_finite():
			_umbrella.global_position = at
		_umbrella.rotation = _tilt
		_handle.global_position = _umbrella.global_position
		_handle.rotation = _tilt
	else:
		# 收起來的傘掛在手肘後面
		var hip := actor.rig.bone(&"hip")
		_closed.global_position = hip.global_position + Vector2(-6.0 * side, -14.0)
		if entry.has("closed_at"):   # 蹲下時放在身後的地上
			var down: Vector2 = entry["closed_at"]
			_closed.position = actor.position + Vector2(down.x * side, down.y)
		_closed.rotation = float(entry.get("closed_tilt", 0.22)) * side + (0.0 if entry.has("closed_at") else actor.rig.bone(&"chest").rotation * 0.4)
	var speed := (actor.position.x - _last_x) / maxf(delta, 0.001)
	_last_x = actor.position.x
	_swing = lerpf(_swing, clampf(-speed * 0.004, -0.5, 0.5) + 0.06 * sin(Time.get_ticks_msec() * 0.004), minf(1.0, delta * 6.0))
	var rest: Vector2 = entry.get("lantern_at", LANTERN_AT)   # 蹲下時放在腳邊
	_lantern.position = actor.position + Vector2(rest.x * side, rest.y)
	var lamp_hand: StringName = entry.get("lantern", &"")   # 手空著就提在手上，不然掛在腰上
	if lamp_hand != &"":
		var held := actor.hand_contact_global(lamp_hand)
		if held.is_finite():
			_lantern.global_position = held
	_lantern.rotation = 0.0 if entry.has("lantern_at") else _swing
	_body_box.position = actor.position + Vector2(0, -24)
	_lantern_box.position = _lantern.position + Vector2(0, 7)
	_canopy_box.global_position = canopy()
	_canopy_box.rotation = _tilt + PI * 0.5

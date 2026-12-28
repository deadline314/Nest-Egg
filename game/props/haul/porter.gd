class_name HaulPorter
extends Node2D
## 搬人的灰衣人（NE-559）：身體、手上的傘、腰上的燈籠與哨子。這裡只管他的樣子與哪裡打得到；要做什麼由 HaulEncounter 決定。
## 他打不傷（待看 103）：子彈用傘面擋下，刀砍來時側身讓開；傘與燈籠也打不壞。

## 有人在身邊揮刀：他要讓開。
signal struck(info: DamageInfo)

## 手與傘的擺法：front、back 是兩隻手掌離腳底中點的位置（面向右），umbrella 是傘面朝哪（弧度，0 是撐在頭上、正的往前倒）、
## 拿傘的是哪一隻手，pose 是身體姿勢。空的手垂著。
const STANCES := {
	&"stand": {"pose": &"idle", "front": Vector2(11, -36), "hold": &"", "lantern": &"front", "tilt": 0.0},
	&"over": {"pose": &"idle", "front": Vector2(9, -27), "lantern": &"front", "back": Vector2(14, -41), "hold": &"back", "tilt": -0.26},
	&"shield": {"pose": &"idle", "back": Vector2(11, -39), "front": Vector2(11, -36), "hold": &"back", "tilt": 1.35},
	&"spread": {"pose": &"idle", "front": Vector2(14, -52), "back": Vector2(4, -53), "hold": &"back", "tilt": -0.5},
	&"grab": {"pose": &"run", "front": Vector2(14, -44), "back": Vector2(13, -40), "hold": &"", "tilt": 0.0},
	&"float": {"pose": &"jump", "back": Vector2(7, -59), "hold": &"back", "tilt": -0.1},
	&"swing": {"pose": &"idle", "front": Vector2(13, -55), "back": Vector2(13, -40), "hold": &"back", "tilt": -0.26},
	&"pull": {"pose": &"idle", "front": Vector2(9, -38), "back": Vector2(11, -40), "hold": &"", "tilt": 0.0},
	&"carry": {"pose": &"walk", "front": Vector2(14, -43), "back": Vector2(10.1, -40.5), "back_angle": -0.1, "hold": &"front", "clasp": &"back", "tilt": 0.42},
	&"bear": {"pose": &"walk", "front": Vector2(15, -27), "back": Vector2(10.1, -40.5), "back_angle": -0.1, "hold": &"", "lantern": &"front", "clasp": &"back", "tilt": 0.0},
	&"light": {"pose": &"idle", "front": Vector2(13, -29), "hold": &"", "lantern": &"front", "tilt": 0.0},
	&"show": {"pose": &"idle", "front": Vector2(17, -47), "hold": &"", "lantern": &"front", "tilt": 0.0},
	&"toss": {"pose": &"idle", "front": Vector2(13, -46), "item": &"can", "back": Vector2(13, -40), "hold": &"back", "tilt": -0.26},
	&"call": {"pose": &"idle", "front": Vector2(7, -51), "item": &"whistle", "back": Vector2(13, -40), "hold": &"back", "tilt": -0.26},
	&"block": {"pose": &"idle", "front": Vector2(15, -45), "back": Vector2(13, -35), "hold": &"", "tilt": 0.0},
	&"wave_off": {"pose": &"idle", "front": Vector2(11, -31), "back": Vector2(15, -42), "hold": &"", "tilt": 0.0},
	&"empty": {"pose": &"idle", "hold": &"", "tilt": 0.0},
	&"bent": {"pose": &"stoop", "front": Vector2(12, -30), "hold": &"", "leans": &"front", "tilt": 0.0},
	&"hook": {"pose": &"idle", "front": Vector2(17, -45), "back": Vector2(6, -36), "hold": &"", "leans": &"front", "closed_turn": -1.25, "tilt": 0.0},
	&"tend": {"pose": &"idle", "front": Vector2(14, -46), "back": Vector2(12, -44), "hold": &"", "tilt": 0.0},
	&"cover": {"pose": &"idle", "back": Vector2(14, -45), "hold": &"back", "tilt": 0.35},
	&"undress": {"pose": &"idle", "front": Vector2(5, -40), "back": Vector2(3, -41), "hold": &"", "closed_at": Vector2(-4.0, -3.0), "closed_tilt": 1.5, "tilt": 0.0},
	&"shed": {"pose": &"idle", "front": Vector2(13, -42), "item": &"coat", "back": Vector2(11, -41), "hold": &"", "closed_at": Vector2(-4.0, -3.0), "closed_tilt": 1.5, "tilt": 0.0},
	&"hang": {"pose": &"idle", "front": Vector2(17, -30), "item": &"coat", "back": Vector2(15, -29), "hold": &"", "closed_at": Vector2(-4.0, -3.0), "closed_tilt": 1.5, "tilt": 0.0},
	&"cuff": {"pose": &"idle", "front": Vector2(12.5, -36), "back": Vector2(14, -39), "hold": &"", "closed_at": Vector2(-4.0, -3.0), "closed_tilt": 1.5, "tilt": 0.0},
	&"sleeve": {"pose": &"idle", "front": Vector2(5.5, -33), "back": Vector2(14, -39), "hold": &"", "closed_at": Vector2(-4.0, -3.0), "closed_tilt": 1.5, "tilt": 0.0},
	&"lay": {"pose": &"stoop", "front": Vector2(12, -23), "back": Vector2(10, -22), "hold": &"", "closed_at": Vector2(-4.0, -3.0), "closed_tilt": 1.5, "tilt": 0.0},
	&"give": {"pose": &"low_kneel", "front": Vector2(13, -20), "back": Vector2(15, -17), "hold": &"", "lantern_at": Vector2(21.0, -11.6), "closed_at": Vector2(-2.0, -3.0), "closed_tilt": 1.5, "tilt": 0.0},
}
## 扛著人時，她的腰擱在肩膀前緣、比肩關節高一點。
const ON_SHOULDER := Vector2(8.5, -4.0)
## 遠側那隻手臂從底下托著她的腿：整條排到她後面去。她比他低一組圖層，所以手臂要再低一組。
const UNDER_LOAD := -2 * WorldLayers.CHARACTER_SPAN
## 傘裡、骨架放在他身後，靠近我們的布在前面：頭在傘底下，手指包住木柄。
const UMBRELLA_DEPTHS: Array[int] = [-9, -8, 7]
## 用靠近我們的手拿時，傘桿在身體和手臂前面、手指後面。
const UMBRELLA_NEAR: Array[int] = [-9, 9, 9]
## 收起來時彎鉤勾在前臂上（手肘到手掌的這個比例），上緣離前臂中線這麼高。
const HANG_ON_ARM := 0.48
const SLEEVE_TOP := 2.6
const LANTERN_ART := "res://art/props/bian_carry/lantern.png"
## 扛人時燈籠掛在腰帶的鐵鉤上；鐵鉤一直都在。位置從骨盆量起。
const HOOK_ART := "res://art/props/bian_carry/belt_hook.png"
const HOOK_AT := Vector2(2.9, -5.9)
const HOOK_WIDTH := 2.8
const HOOK_CRADLE := Vector2(1.5, 3.35)
const LANTERN_WIDTH := 5.45
const CARRY_ART := "res://art/props/bian_carry/%s.png"
## 拿在前手的東西 → [寬（世界像素）, 手握在圖上的哪裡（比例）]。
const ITEMS := {&"can": [4.4, Vector2(0.5, 0.5)], &"whistle": [4.6, Vector2(0.85, 0.5)], &"coat": [17.0, Vector2(0.5, 0.05)]}
## 哨子平常繫在鐵鉤旁邊。
const COAT_TINT := Color(0.46, 0.48, 0.53)
const WHISTLE_AT := Vector2(-2.6, -4.2)
const LANTERN_COLOR := Color(1.0, 0.7, 0.36)
const LANTERN_ENERGY := 2.6
## 燈籠紙的亮度：不要亮成一顆黃球。
const LANTERN_TINT := Color(0.88, 0.8, 0.74)
const TURN_SPEED := 9.0
const OPEN_WAIT := 1.2   ## 撐傘最多等手舉多久
## 子彈來的時候傘面往前擋多久、朝那一邊倒幾弧度、轉過去比平常快幾倍。
const WARD_SECONDS := 0.45
const WARD_TILT := 1.3
const WARD_TURN := 3.0
## 不是子彈、來自這麼近的地方就是刀。
const BLADE_REACH := 110.0

var actor: CutsceneActor
var has_umbrella := true
## 她的槍口已經貼在他身上（HaulEncounter 每一格填）；子彈的 origin 是打中的位置，看不出開槍的人多近。
var muzzle_close := false
var stance: StringName = &"over"
var shown := 1.0
var has_whistle := true
## 凜把燈籠帶走了（NE-614）就沒有。
var has_lantern := true
## 沒有傘、燈籠與哨子的同伴。
var plain := false

var _umbrella: PatchedUmbrella
var _lantern: Sprite2D
var _hook: Sprite2D
var _items := {}
var _dressed: CharacterRig
var _bare: CharacterRig
var _light: PointLight2D
var _body_box: Hurtbox
var _canopy_box: Hurtbox
var _opening := 0.0
var _arm_is_under := false
var _tilt := 0.0
var _swing := 0.0
var _last_x := 0.0
var _ward_left := 0.0
var _ward_side := 1
var _ward_from: StringName   ## 擋完要回到哪個擺法


## bare_id 是脫掉外套的外觀，和 rig_id 同一副骨架；先備好，脫的那一刻才不會頓一下。
func setup(rig_id: String, bare_id := "") -> bool:
	actor = CutsceneActor.new()
	actor.process_mode = Node.PROCESS_MODE_INHERIT
	actor.on_level = true
	add_child(actor)
	if not actor.setup(&"greycoat", rig_id, "", 1.0, ""):
		push_error("[HaulPorter] 找不到外觀 %s" % rig_id)
		return false
	actor.rig.use_level_lighting = true
	_dressed = actor.rig
	if not bare_id.is_empty():
		_bare = CharacterRig.new()
		_bare.use_level_lighting = true
		_bare.hide()
		actor.add_child(_bare)
		if _bare.setup(bare_id, "npc"):
			_bare.footstep_db = _dressed.footstep_db
		else:
			push_error("[HaulPorter] 找不到外觀 %s，外套脫不下來" % bare_id)
			_bare.queue_free()
			_bare = null
	process_priority = 1   # 等演員這一格的手算完，傘才放上去
	_umbrella = PatchedUmbrella.new()
	_umbrella.depths = UMBRELLA_DEPTHS
	_umbrella.hung_depths = [7, 9]
	add_child(_umbrella)
	_hook = _picture([HOOK_ART, Rect2(), HOOK_WIDTH], Vector2.ZERO, 5)
	_lantern = _picture([LANTERN_ART, Rect2(), LANTERN_WIDTH], Vector2(0.5, 0.035), 6)
	for id: StringName in ITEMS:
		_items[id] = _picture([CARRY_ART % id, Rect2(), ITEMS[id][0]], ITEMS[id][1], 8 if id == &"coat" else 6)
		_items[id].hide()
	_light = LightKit.create_point_light(LANTERN_COLOR, 72.0, LANTERN_ENERGY)
	_lantern.add_child(_light)
	_light.scale = Vector2.ONE / _lantern.scale
	_light.position = Vector2(0.0, _lantern.texture.get_height() * 0.715)
	_body_box = _box(Vector2(14, 46))
	_body_box.position = Vector2(0, -24)
	_canopy_box = _box(Vector2(9, 52))
	return true


## 穿著外套，或只剩裡面那一套。
func wear_coat(on: bool) -> void:
	var next := _dressed if on or _bare == null else _bare
	if next == actor.rig:
		return
	next.facing = actor.rig.facing
	actor.rig.hide()
	next.show()
	actor.rig = next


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


func _box(size: Vector2) -> Hurtbox:
	var health := HealthComponent.new()
	add_child(health)
	health.setup(1, 0.0)
	var box := Hurtbox.new()
	add_child(box)
	box.setup(Combat.Team.ENEMY, health, size)
	box.hit_material = &"canopy"
	box.presents_own_guard_feedback = true
	box.guard = _answer
	return box


## 刀砍空，其他的全部由傘面擋下。槍口貼著他時傘撐不開（會插到她身上），一樣側身讓開。
func _answer(info: DamageInfo) -> Hurtbox.Guard:
	var close := muzzle_close if info.is_projectile else absf(info.origin.x - actor.global_position.x) < BLADE_REACH
	if close and not info.environmental:
		struck.emit(info)
		return Hurtbox.Guard.MISS
	_ward(info)
	return Hurtbox.Guard.BLOCK


## 傘面轉到子彈來的那一邊，布抖一下、甩出幾滴水，他照樣走。
func _ward(info: DamageInfo) -> void:
	_ward_side = 1 if info.origin.x >= actor.global_position.x else -1
	if _ward_left <= 0.0 and stance != &"shield":
		var was := stance
		take(&"shield", 0.08)
		_ward_from = was
	_ward_left = WARD_SECONDS
	_umbrella.jolt()
	var at := info.contact_point if info.contact_point.is_finite() else canopy()
	Fx.sparks(at, Color(0.86, 0.84, 0.78), 3, 150.0, 0.16)
	Fx.burst(at, Color(0.66, 0.74, 0.82), 4, 90.0, 0.35)
	Sfx.play(&"umbrella_hit", -3.0)


## time 是 0 就是直接擺成那樣（他還沒被看到），不出聲。
func take(next: StringName, time := 0.2) -> void:
	_ward_from = &""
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
	_arm_under(entry.has("clasp"))
	if actor.pose != entry["pose"]:
		actor.set_pose(entry["pose"])
	for hand: String in ["front", "back"]:
		if not entry.has(hand):
			actor.set_hand_target({"hand": hand, "release": true, "time": time})
			continue
		var at: Vector2 = entry[hand]
		var toward := Vector2(at.x * actor.facing, at.y)
		var angle: float = entry.get(hand + "_angle", (at - Vector2(-2, -48)).angle())
		actor.set_hand_target({"hand": hand, "space": "actor", "to": [toward.x, toward.y], "time": time,
			"angle": angle if actor.facing > 0 else PI - angle, "grip": StringName(hand) in [entry["hold"], entry.get("lantern", &""), entry.get("leans", &""), entry.get("clasp", &"")] and actor.rig.has_hand_grip(StringName(hand))})   # 沒有握拳圖的外觀張著手拿


func _arm_under(on: bool) -> void:
	if on == _arm_is_under:
		return
	_arm_is_under = on
	for row: Array in actor.rig.body_items():
		if row[1] in [&"arm_back_upper", &"arm_back_lower", &"hand_back"]:
			(row[0] as CanvasItem).z_index += UNDER_LOAD if on else -UNDER_LOAD


func _umbrella_sound(id: StringName, time := 1.0) -> void:
	if time > 0.0 and has_umbrella and not plain and visible and shown > 0.0:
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
	_canopy_box.enabled = on and has_umbrella


## 走進暗處或從暗處走出來。燈籠的光留著，先看得到光才看得到人。
func show_body(amount: float) -> void:
	shown = clampf(amount, 0.0, 1.0)
	var tint := Color(shown, shown, shown, smoothstep(0.0, 0.6, shown))
	actor.modulate = tint
	_umbrella.modulate = tint
	_hook.modulate = tint
	for id: StringName in _items:
		_items[id].modulate = tint * (COAT_TINT if id == &"coat" else Color.WHITE)


func show_lantern(amount: float) -> void:
	_light.energy = LANTERN_ENERGY * amount
	_lantern.modulate = Color(LANTERN_TINT, amount)


## 燈籠照得比平常亮幾倍（x）、遠幾倍（y）。
func lantern_reach(times: Vector2) -> void:
	_light.energy = LANTERN_ENERGY * times.x
	_light.texture_scale *= times.y


func shoulder() -> Vector2:
	return actor.rig.bone(&"arm_front_upper").global_position + Vector2(ON_SHOULDER.x * actor.facing, ON_SHOULDER.y)


func canopy() -> Vector2:
	return _umbrella.canopy()


func _process(delta: float) -> void:
	if _ward_left > 0.0:
		_ward_left -= delta
		if _ward_left <= 0.0 and _ward_from != &"":
			take(_ward_from, 0.15)
	var side := actor.facing
	var entry: Dictionary = STANCES[stance]
	_wait_for_hand(entry, delta)
	var hold: StringName = entry["hold"] if _opening <= 0.0 else &""
	var stowed := hold == &""
	_umbrella.visible = not plain and has_umbrella
	var on_arm := stowed and not entry.has("closed_at") and not entry.has("leans")
	var look: StringName = &"hung" if on_arm else (&"closed" if stowed else &"open")
	_umbrella.depths = UMBRELLA_NEAR if hold == &"front" else UMBRELLA_DEPTHS
	if _umbrella.state != look:
		_umbrella.state = look
	_umbrella.ground_y = actor.global_position.y
	_lantern.visible = not plain and has_lantern
	var warding := _ward_left > 0.0
	var goal := WARD_TILT * _ward_side if warding else float(entry["tilt"]) * side
	_tilt = lerp_angle(_tilt, goal, 1.0 - exp(-TURN_SPEED * (WARD_TURN if warding else 1.0) * delta))
	_umbrella.scale.x = 1.0
	if not stowed:
		var at := actor.hand_contact_global(hold)
		if at.is_finite():
			_umbrella.global_position = at
		_umbrella.rotation = _tilt
	elif on_arm:   # 傘尖朝下，彎鉤的內側壓在袖子上緣
		var elbow := actor.rig.bone(&"arm_front_lower").global_position
		var wrist := actor.rig.bone(&"hand_front").global_position
		var across := (wrist - elbow).normalized().orthogonal() * (1.0 if side > 0 else -1.0)
		_umbrella.scale.x = float(side)
		_umbrella.rotation = PI + _swing * 0.5
		_umbrella.global_position = elbow.lerp(wrist, HANG_ON_ARM) + across * SLEEVE_TOP \
			- _umbrella.global_transform.basis_xform(PatchedUmbrella.CROOK)
	elif entry.has("leans"):   # 喘氣時拄著傘，或倒過來用傘柄勾
		var at := actor.hand_contact_global(entry["leans"])
		if at.is_finite():
			_umbrella.global_position = at
		_umbrella.scale.x = float(side)
		_umbrella.rotation = float(entry.get("closed_turn", PI)) * side
	else:   # 放在身後的地上。給的是傘尖的位置。
		var down: Vector2 = entry["closed_at"]
		_umbrella.scale.x = float(-side)   # 平放時彎鉤朝上，才不會沉進地裡
		_umbrella.rotation = float(entry["closed_tilt"]) * side
		_umbrella.position = actor.position + Vector2(down.x * side, down.y) - PatchedUmbrella.CLOSED_TIP.rotated(_umbrella.rotation)
	var speed := (actor.position.x - _last_x) / maxf(delta, 0.001)
	_last_x = actor.position.x
	_swing = lerpf(_swing, clampf(-speed * 0.004, -0.5, 0.5) + 0.06 * sin(Time.get_ticks_msec() * 0.004), minf(1.0, delta * 6.0))
	var hip := actor.rig.bone(&"hip")
	_hook.visible = not plain
	_hook.scale.x = absf(_hook.scale.x) * side
	_hook.global_position = hip.to_global(HOOK_AT)
	_place_items(entry, side)
	_lantern.global_position = _hook.global_position + Vector2(HOOK_CRADLE.x * side, HOOK_CRADLE.y)
	if entry.has("lantern_at"):   # 蹲下時放在腳邊
		var rest: Vector2 = entry["lantern_at"]
		_lantern.position = actor.position + Vector2(rest.x * side, rest.y)
	var lamp_hand: StringName = entry.get("lantern", &"")   # 手空著就提在手上，不然掛在腰上
	if lamp_hand != &"":
		var held := actor.hand_contact_global(lamp_hand)
		if held.is_finite():
			_lantern.global_position = held
	_lantern.rotation = 0.0 if entry.has("lantern_at") else _swing
	_body_box.position = actor.position + Vector2(0, -24)
	_canopy_box.global_position = canopy()
	_canopy_box.rotation = _tilt + PI * 0.5


## 手上的東西跟著前手；哨子沒在吹的時候繫在腰上。
func _place_items(entry: Dictionary, side: int) -> void:
	var held: StringName = entry.get("item", &"")
	var hand := actor.hand_contact_global(&"front")
	for id: StringName in _items:
		var item: Sprite2D = _items[id]
		item.visible = not plain and (id == held or id == &"whistle") and (has_whistle or id != &"whistle")
		if not item.visible:
			continue
		item.scale.x = absf(item.scale.x) * side
		item.rotation = 0.0
		if id == held and hand.is_finite():
			item.global_position = hand
		else:
			item.global_position = actor.rig.bone(&"hip").to_global(WHISTLE_AT)
			item.rotation = (1.2 + _swing) * side
